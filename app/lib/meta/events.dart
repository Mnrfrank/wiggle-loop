// ===== F-14: CHAPTER EVENTS =====
// Limited-time themed mini-chapters, four a year on the player's own calendar
// (offline: the date decides). Each event is 10 levels from its own seed
// space, ramping through the campaign's rules; finishing all 10 unlocks the
// event's skin forever. Event levels never touch campaign progress.
import 'daily.dart' show dayDate;

const int kEventLevels = 10;

class GameEvent {
  const GameEvent(this.id, this.name, this.tagline, this.startMonth, this.startDay, this.days, this.skin, this.emblem, this.chapters);
  final String id, name, tagline;
  final int startMonth, startDay, days; // yearly window
  final String skin; // skin id unlocked by finishing all levels
  final String emblem; // sprite name
  final List<int> chapters; // 0-based chapter rules for levels 1..10 (ramping)

  /// The window containing [day] (start day number, end day number exclusive),
  /// or null when the event is not on.
  (int, int)? windowAt(int day) {
    final d = dayDate(day);
    for (final y in [d.year - 1, d.year]) {
      final start = _dayOf(DateTime.utc(y, startMonth, startDay));
      if (day >= start && day < start + days) return (start, start + days);
    }
    return null;
  }

  /// The next start day strictly after [day].
  int nextStart(int day) {
    final d = dayDate(day);
    for (final y in [d.year, d.year + 1]) {
      final start = _dayOf(DateTime.utc(y, startMonth, startDay));
      if (start > day) return start;
    }
    return _dayOf(DateTime.utc(d.year + 2, startMonth, startDay));
  }

  /// Which yearly run of the event [day] belongs to (seeds differ per year).
  int seasonOf(int day) => dayDate(windowAt(day)?.$1 ?? day).year;
}

int _dayOf(DateTime utc) => utc.difference(DateTime.utc(2026, 1, 1)).inDays;

const List<GameEvent> kEvents = [
  GameEvent('pumpkin', 'Pumpkin Patch', 'Autumn tracks through the pumpkin field', 10, 15, 32, 'pumpkin', 'event_pumpkin',
      [1, 1, 2, 2, 3, 3, 4, 4, 5, 5]),
  GameEvent('snow', 'Snow Fest', 'Wiggle through the winter woods', 12, 10, 32, 'frost', 'event_snow', [1, 2, 2, 3, 4, 5, 6, 6, 7, 7]),
  GameEvent('blossom', 'Blossom Days', 'Spring routes under the cherry trees', 3, 20, 32, 'blossom', 'event_blossom',
      [1, 2, 3, 3, 4, 5, 6, 7, 8, 9]),
  GameEvent('sunny', 'Sunny Days', 'Summer loops by the seaside', 7, 1, 31, 'sunny', 'event_sunny', [2, 3, 4, 5, 6, 7, 8, 9, 10, 11]),
];

GameEvent eventById(String id) => kEvents.firstWhere((e) => e.id == id, orElse: () => kEvents.first); // E-9: an old save's id never throws

/// The event on at [day], if any.
GameEvent? activeEvent(int day) {
  for (final e in kEvents) {
    if (e.windowAt(day) != null) return e;
  }
  return null;
}

/// The next event to start after [day] and its start day.
(GameEvent, int) nextEvent(int day) {
  GameEvent? best;
  var at = 1 << 30;
  for (final e in kEvents) {
    final s = e.nextStart(day);
    if (s < at) {
      at = s;
      best = e;
    }
  }
  return (best!, at);
}

/// Seed of event level [i] in [season] (disjoint from campaign and daily).
int eventSeed(GameEvent e, int season, int i, int attempt) =>
    3000017 + kEvents.indexOf(e) * 1000003 + season * 7919 + i * 104729 + attempt * 15485863;

/// LevelDef index used for an event level (logs / session maps only).
int eventIndex(GameEvent e, int i) => 200000 + kEvents.indexOf(e) * 100 + i;

/// Key for an event level's best stars in the save.
String eventKey(GameEvent e, int season, int i) => '${e.id}.$season.$i';
