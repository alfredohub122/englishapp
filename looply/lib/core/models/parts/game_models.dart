part of '../app_models.dart';

class LooplyGame {
  const LooplyGame({required this.title, required this.category, required this.players, required this.artColor, required this.index, required this.description, this.url});
  final String title;
  final String category;
  final String players;
  final Color artColor;
  final int index;
  final String description;
  final String? url;
}

const List<LooplyGame> looplyGames = [
  LooplyGame(
    title: 'Zombie Rush', category: 'Acção', players: '1 jogador', artColor: Color(0xFF496A43), index: 0,
    description: 'Sobrevive a vagas de zombies e resiste o máximo de tempo possível.',
    url: 'https://browseit-games.browseit-community.workers.dev/play/zombie-rush',
  ),
  LooplyGame(
    title: '2048', category: 'Puzzle', players: '1 jogador', artColor: Color(0xFFB58A56), index: 1,
    description: 'Combina blocos com o mesmo número e tenta alcançar a peça 2048.',
    url: 'https://browseit-games.browseit-community.workers.dev/play/2048',
  ),
  LooplyGame(
    title: 'Wordle Unlimited', category: 'Palavras', players: '1 jogador', artColor: Color(0xFF477C63), index: 2,
    description: 'Descobre a palavra escondida usando as pistas das letras.',
    url: 'https://browseit-games.browseit-community.workers.dev/play/wordle-unlimited',
  ),
  LooplyGame(
    title: 'Google Dino', category: 'Arcade', players: '1 jogador', artColor: Color(0xFF67727B), index: 3,
    description: 'Salta por cima dos obstáculos e tenta chegar cada vez mais longe.',
    url: 'https://browseit-games.browseit-community.workers.dev/play/google-dino',
  ),
  LooplyGame(
    title: 'Agar.io Lite', category: 'Arcade', players: '1 jogador', artColor: Color(0xFF438E82), index: 4,
    description: 'Controla uma célula, recolhe partículas e cresce sem seres absorvido.',
    url: 'https://browseit-games.browseit-community.workers.dev/play/agar-io-lite',
  ),
  LooplyGame(
    title: 'Soccer Random', category: 'Desporto', players: '1–2 jogadores', artColor: Color(0xFF438A5B), index: 5,
    description: 'Disputa partidas de futebol arcade com física imprevisível.',
    url: 'https://browseit-games.browseit-community.workers.dev/play/soccer-random',
  ),
  LooplyGame(
    title: 'Flappy Bird', category: 'Arcade', players: '1 jogador', artColor: Color(0xFF4A8DAE), index: 6,
    description: 'Mantém a ave no ar e atravessa os espaços entre os tubos.',
    url: 'https://browseit-games.browseit-community.workers.dev/play/flappy-bird',
  ),
];
