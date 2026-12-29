import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/app_settings.dart';
import 'package_importer.dart';
import 'stations_catalog.dart';

class SettingsRepository {
  static const _kSourceType = 'source_type';
  static const _kSourcePath = 'source_path';
  static const _kDisabled = 'disabled_stations';
  static const _kLastStation = 'last_station_id';
  static const _kEqPreset = 'eq_preset';
  static const _kEqGains = 'eq_gains_db';
  static const _kEqCustomGains = 'eq_custom_gains_db';
  static const _kTuningNoise = 'tuning_noise_enabled';
  static const _kVolumeGain = 'volume_gain_enabled';

  /// Fila estática de saves: instâncias diferentes do
  /// repositório (controller, tela) salvando ao mesmo tempo
  /// não intercalam as chaves — o último save vence inteiro,
  /// não metade de cada um.
  static Future<void> _saveQueue = Future<void>.value();

  /// Leitura defensiva por chave: tipo errado gravado numa
  /// chave (versão antiga, dado corrompido) volta null e cai
  /// no padrão daquela chave, sem derrubar o init inteiro.
  static T? _safe<T>(T? Function() read) {
    try {
      return read();
    } catch (_) {
      return null;
    }
  }

  static List<String>? _safeStringList(
    SharedPreferences prefs,
    String key,
  ) {
    return _safe(() {
      final raw = prefs.getStringList(key);
      // Cópia força a conversão dos elementos aqui dentro:
      // lista com elemento de outro tipo estoura no cast.
      return raw == null ? null : List<String>.of(raw);
    });
  }

  /// Ganho saneado: NaN/infinito vira 0, resto clamp ±10 dB.
  static double _cleanGain(double gain) => gain.isFinite
      ? gain.clamp(kEqMinDb, kEqMaxDb).toDouble()
      : 0;

  static List<double> _parseGains(List<String>? raw) {
    if (raw == null || raw.length != 5) return const [0, 0, 0, 0, 0];
    return [
      for (final text in raw) _cleanGain(double.tryParse(text) ?? 0),
    ];
  }

  Future<AppSettings> load() async {
    // Espera saves em curso: ler no meio de um save pegaria
    // metade das chaves novas e metade das antigas.
    await _saveQueue;
    final prefs = await SharedPreferences.getInstance();
    final gains = _parseGains(_safeStringList(prefs, _kEqGains));
    // 'Manual' era o nome antigo do ajuste à mão; preset desconhecido
    // com ganhos salvos também vira Personalizado, sem perder nada.
    final storedPreset = _safe(() => prefs.getString(_kEqPreset));
    final preset = switch (storedPreset) {
      null => 'Padrão',
      // 'Plano' era o nome antigo do preset zerado.
      'Plano' => 'Padrão',
      // Nomes antigos do ajuste à mão migram sem perder ganhos.
      'Manual' || 'Personalizada' => kEqCustomPreset,
      // Preset removido da lista: volta para o Padrão, com
      // ganhos zerados (não vira Personalizado).
      final p when kEqRemovedPresets.contains(p) => 'Padrão',
      final p when kEqPresets.containsKey(p) || p == kEqCustomPreset => p,
      _ => kEqCustomPreset,
    };
    final customRaw = _safeStringList(prefs, _kEqCustomGains);
    final sourceType = switch (_safe(() => prefs.getString(_kSourceType))) {
      'folder' => MusicSourceType.folder,
      'internal' => MusicSourceType.internal,
      _ => MusicSourceType.zipFile,
    };
    var sourcePath = _safe(() => prefs.getString(_kSourcePath)) ?? '';
    if (sourceType == MusicSourceType.internal) {
      // Pasta interna é derivada do app, não do caminho
      // absoluto salvo: ele muda se o app for reinstalado/
      // movido e o salvo apontaria para o nada. Sem import
      // circular: package_importer não importa este arquivo.
      try {
        sourcePath = (await PackageImporter().internalDir()).path;
      } catch (_) {
        // Sem path_provider (teste/ambiente estranho): mantém
        // o caminho salvo como último recurso.
      }
    }
    return AppSettings(
      sourceType: sourceType,
      sourcePath: sourcePath,
      // Id de estação fora do catálogo não pode travar fileira/settings.
      disabledStationIds: (_safeStringList(prefs, _kDisabled) ?? const [])
          .where((id) => stationById(id) != null)
          .toSet(),
      // Última estação fora do catálogo vira null (controller sintoniza
      // a primeira visível com músicas).
      lastStationId: stationById(
        _safe(() => prefs.getString(_kLastStation)) ?? '',
      )?.id,
      eqPreset: preset,
      // Preset pronto manda nos ganhos: assim a normalização
      // de volume das curvas vale também para quem já tinha
      // um preset salvo com os reforços antigos. Ajuste à
      // mão (Personalizado) mantém os ganhos salvos.
      eqGainsDb: kEqPresets[preset] ?? gains,
      // Sem personalizada salva ainda, a última à mão é a atual.
      eqCustomGainsDb: customRaw == null && preset == kEqCustomPreset
          ? gains
          : _parseGains(customRaw),
      tuningNoiseEnabled:
          _safe(() => prefs.getBool(_kTuningNoise)) ?? true,
      // Sem valor salvo (instalação antiga): ligado.
      volumeGainEnabled:
          _safe(() => prefs.getBool(_kVolumeGain)) ?? true,
    );
  }

  /// Salva serializado na fila estática; o future devolvido
  /// completa (ou falha) com ESTE save.
  Future<void> save(AppSettings settings) {
    final result = _saveQueue.then((_) => _saveNow(settings));
    _saveQueue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _saveNow(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kSourceType,
      switch (settings.sourceType) {
        MusicSourceType.folder => 'folder',
        MusicSourceType.internal => 'internal',
        MusicSourceType.zipFile => 'zip',
      },
    );
    await prefs.setString(_kSourcePath, settings.sourcePath);
    await prefs.setStringList(
      _kDisabled,
      settings.disabledStationIds.toList(),
    );
    if (settings.lastStationId != null) {
      await prefs.setString(_kLastStation, settings.lastStationId!);
    } else {
      await prefs.remove(_kLastStation);
    }
    await prefs.setString(_kEqPreset, settings.eqPreset);
    await prefs.setStringList(
      _kEqGains,
      settings.eqGainsDb.map((g) => _cleanGain(g).toString()).toList(),
    );
    await prefs.setStringList(
      _kEqCustomGains,
      settings.eqCustomGainsDb
          .map((g) => _cleanGain(g).toString())
          .toList(),
    );
    await prefs.setBool(_kTuningNoise, settings.tuningNoiseEnabled);
    await prefs.setBool(_kVolumeGain, settings.volumeGainEnabled);
  }
}
