// ===== F-13: BOSS FINALES =====
// Every chapter finale (the painting level) is a boss race: a rival Beetle
// crawls once round the rim of the board while you build. Escape before it
// finishes its lap and you win the chapter's trophy. Lose the race and the
// level still counts — it only gloats. The finale levels themselves are
// untouched (paintings and hashes stay identical).
//
// The Beetle's lap time is one of the level's own medal targets (so it is
// always beatable with 3 stars), tougher through the game: bronze pace for
// chapters 1-5, silver for 6-12, gold for 13-20.
import 'dart:ui';

import '../board/level_def.dart';
import '../levels/chapters.dart' show kCampaignLevels, kLevelsPerChapter;
import 'medals.dart';

const String kRivalName = 'Beetle';

// H-1: endless finales too. N-1: a chapter's last level is its boss even when
// an endless chapter found no picture route (its plain fallback finale)
bool isBossLevel(LevelDef l) =>
    l.index >= 0 && l.index < kCampaignLevels && ((l.meta?.picture ?? false) || l.index % kLevelsPerChapter == kLevelsPerChapter - 1);

Medal rivalPace(int chapter) => chapter <= 5
    ? Medal.bronze
    : chapter <= 12
        ? Medal.silver
        : Medal.gold;

double rivalSeconds(MedalTimes m, int chapter) => switch (rivalPace(chapter)) {
      Medal.gold => m.gold,
      Medal.silver => m.silver,
      _ => m.bronze,
    };

/// The Beetle's shell, a candy colour per chapter (the sprite is white; the
/// game tints it, like the snake).
const List<Color> _shells = [
  Color(0xFFFF6B8B), Color(0xFFFF8A3D), Color(0xFFFFC93C), Color(0xFF7EE787), Color(0xFF3FD69B),
  Color(0xFF3DC2F2), Color(0xFF6C8CFF), Color(0xFFA35CF0), Color(0xFFE05CC6), Color(0xFFFF5A5A),
];

Color rivalShell(int chapter) => _shells[(chapter - 1) % _shells.length];
