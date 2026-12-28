import 'dart:ui';

import '../domain/models/station.dart';

/// Catálogo de estações — TODAS as rádios, o mais autêntico possível.
///
/// Lista montada em 28/12/2026 a partir das estações citadas pelo Bruno
/// (vídeo de referência) + listas públicas pós-lançamento baseadas nos
/// créditos do jogo (26 estações: 24 de música — incluindo Worldwide FM,
/// Symphony FM e os DJ mixes DJ Stevie J e Bodega the DJ, adicionados a
/// pedido do Bruno — e 2 talk; 2 das musicais são secretas). Se aparecer
/// estação nova, é só adicionar
/// uma entrada aqui: o [Station.id] vira o nome da pasta no pacote de
/// músicas e o resto do app se adapta sozinho.
///
/// Logos: por enquanto placeholders temáticos desenhados no app
/// (nome estilizado + cores próprias). Para usar o logo real, coloque o
/// PNG em `assets/stations/<id>.png` e preencha [Station.logoAsset].
/// Ver `assets/stations/README.md`.
const List<Station> kStations = [
  Station(
    id: 'flash-fm',
    name: 'Flash FM',
    genre: 'Pop',
    tagline: 'O som de Vice City',
    colorA: Color(0xFFFF2E88),
    colorB: Color(0xFFFF9E00),
  ),
  Station(
    id: 'emotion-98-3',
    name: 'Emotion 98.3',
    genre: 'Soft rock / baladas',
    tagline: 'Para dirigir pensando na vida',
    colorA: Color(0xFF7B2FF7),
    colorB: Color(0xFFF107A3),
  ),
  Station(
    id: 'dirty-south-classics',
    name: 'Dirty South Classics',
    genre: 'Rap sulista clássico',
    tagline: 'Direto do sul',
    colorA: Color(0xFFF5A623),
    colorB: Color(0xFFB71C1C),
  ),
  Station(
    id: 'vcrr',
    name: 'VCRR',
    genre: 'Rap moderno',
    tagline: 'Vice City Rap Radio',
    colorA: Color(0xFF00C9FF),
    colorB: Color(0xFF3A1C71),
  ),
  Station(
    id: 'honey-fm',
    name: 'Honey FM',
    genre: 'R&B / soul anos 90',
    tagline: 'Doce como mel',
    colorA: Color(0xFFFFB347),
    colorB: Color(0xFFFF5E62),
  ),
  Station(
    id: 'cocoteo-fm',
    name: 'Cocoteo FM',
    genre: 'Latino moderno',
    tagline: 'Perreo en Leonida',
    colorA: Color(0xFF00F5A0),
    colorB: Color(0xFF00D9F5),
  ),
  Station(
    id: 'radio-la-ola',
    name: 'Radio La Ola',
    genre: 'Latino clássico / salsa',
    tagline: 'La ola que te lleva',
    colorA: Color(0xFFFF512F),
    colorB: Color(0xFFDD2476),
  ),
  Station(
    id: 'vice-city-fm',
    name: 'Vice City FM',
    genre: 'Pop anos 80',
    tagline: 'Clássicos de 1986',
    colorA: Color(0xFFFC466B),
    colorB: Color(0xFF3F5EFB),
  ),
  Station(
    id: 'v-rock',
    name: 'V-Rock',
    genre: 'Rock',
    tagline: 'O rock de Vice City',
    colorA: Color(0xFF232526),
    colorB: Color(0xFFE53935),
  ),
  Station(
    id: 'the-chamber-106-6',
    name: 'The Chamber 106.6',
    genre: 'Metal',
    tagline: 'Peso sem piedade',
    colorA: Color(0xFF0F0C29),
    colorB: Color(0xFF8E0E00),
  ),
  Station(
    id: 'gloriana-blues',
    name: 'Gloriana Blues Radio',
    genre: 'Blues',
    tagline: 'Blues da Gloriana',
    colorA: Color(0xFF1D4350),
    colorB: Color(0xFFA43931),
  ),
  Station(
    id: 'leonida-jazz-radio',
    name: 'Leonida Jazz Radio',
    genre: 'Jazz',
    tagline: 'Jazz de Leonida',
    colorA: Color(0xFF355C7D),
    colorB: Color(0xFFF8B195),
  ),
  Station(
    id: 'kaleidoscope-fm',
    name: 'Kaleidoscope FM',
    genre: 'Covers internacionais',
    tagline: 'Clássicos em outras línguas',
    colorA: Color(0xFF8E2DE2),
    colorB: Color(0xFF4A00E0),
  ),
  Station(
    id: 'stockyard-fm',
    name: 'Stockyard FM',
    genre: 'Indie / eletrônico',
    tagline: 'O som do curral chique',
    colorA: Color(0xFF11998E),
    colorB: Color(0xFF38EF7D),
  ),
  Station(
    id: 'circoloco-records-radio',
    name: 'CircoLoco Records Radio',
    genre: 'House / club',
    tagline: 'A pista não para',
    colorA: Color(0xFF000000),
    colorB: Color(0xFFFFD200),
  ),
  Station(
    id: 'afrobank-fm',
    name: 'AfroBank FM',
    genre: 'Amapiano / clássicos africanos',
    tagline: 'O banco do ritmo',
    colorA: Color(0xFFF7971E),
    colorB: Color(0xFF1D976C),
  ),
  Station(
    id: 'back-country-radio',
    name: 'Back Country Radio',
    genre: 'Country renegado',
    tagline: 'Country sem coleira',
    colorA: Color(0xFF8E5B2F),
    colorB: Color(0xFF3E2723),
  ),
  Station(
    id: 'radio-on-u',
    name: 'Radio On-U',
    genre: 'Reggae / dub',
    tagline: 'Dub de Leonida',
    colorA: Color(0xFF1D976C),
    colorB: Color(0xFFF9D423),
  ),
  Station(
    id: 'the-vault',
    name: 'The Vault Radio',
    genre: 'Dance / rave (secreta)',
    tagline: 'Direto do cofre',
    colorA: Color(0xFF283048),
    colorB: Color(0xFF859398),
    isSecret: true,
  ),
  Station(
    id: 'the-sniper-of-la-perle',
    name: 'The Sniper of La Perle',
    genre: 'Kompa / rap caribenho (secreta)',
    tagline: 'La Perle no alvo',
    colorA: Color(0xFF0BA360),
    colorB: Color(0xFF3CBA92),
    isSecret: true,
  ),
  Station(
    id: 'worldwide-fm',
    name: 'Worldwide FM',
    genre: 'Acid jazz / funk',
    tagline: 'O mundo inteiro numa rádio',
    colorA: Color(0xFF00B4DB),
    colorB: Color(0xFF0083B0),
  ),
  Station(
    id: 'symphony-fm',
    name: 'Symphony FM',
    genre: 'Música clássica',
    tagline: 'Clássicos de verdade',
    colorA: Color(0xFF3E5151),
    colorB: Color(0xFFDECBA4),
  ),
  Station(
    id: 'dj-stevie-j',
    name: 'DJ Stevie J',
    genre: 'Mix de rap',
    tagline: 'O mix do Stevie J',
    colorA: Color(0xFF8E2DE2),
    colorB: Color(0xFFFF6A00),
  ),
  Station(
    id: 'bodega-the-dj',
    name: 'Bodega the DJ',
    genre: 'Mix de rap',
    tagline: 'Direto da bodega',
    colorA: Color(0xFFF83600),
    colorB: Color(0xFFF9D423),
  ),
  Station(
    id: 'the-wipe',
    name: 'The Wipe',
    genre: 'Talk / conversa',
    tagline: 'Conversa fiada de Leonida',
    colorA: Color(0xFF4568DC),
    colorB: Color(0xFFB06AB3),
    isTalk: true,
  ),
  Station(
    id: 'wktt',
    name: 'WKTT',
    genre: 'Talk / conversa',
    tagline: 'A voz do povo (ou não)',
    colorA: Color(0xFFB24592),
    colorB: Color(0xFFF15F79),
    isTalk: true,
  ),
];

Station? stationById(String id) {
  for (final station in kStations) {
    if (station.id == id) return station;
  }
  return null;
}
