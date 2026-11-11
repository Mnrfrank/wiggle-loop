// ===== F-6: SNAKE SKINS =====
// Same six skins as the web build: four unlock by total stars (0/60/180/400),
// two are premium (IAP, wired in F-7). The equipped skin tints the snake (the
// Blender ball sprite is white) and colours the trail, ignition confetti and
// gallery paintings — cosmetics change the paintings.
import 'dart:ui';

class Skin {
  const Skin(this.id, this.name, this.body, this.head, this.trail, {this.stars = 0, this.sku, this.price});
  final String id, name;
  final Color body, head, trail;
  final int stars; // total stars needed (free skins)
  final String? sku, price; // premium skins

  bool get premium => sku != null;
}

const List<Skin> kSkins = [
  Skin('meadow', 'Meadow', Color(0xFF7EE787), Color(0xFF9FF2A5), Color(0xFF7EE787)),
  Skin('ember', 'Ember', Color(0xFFFF8A5B), Color(0xFFFFB38F), Color(0xFFFF7A45), stars: 60),
  Skin('ocean', 'Ocean', Color(0xFF5BC0FF), Color(0xFF9AD9FF), Color(0xFF4FB3FF), stars: 180),
  Skin('candy', 'Candy', Color(0xFFFF7AD9), Color(0xFFFFB0EA), Color(0xFFFF6FD2), stars: 400),
  Skin('aurora', 'Aurora', Color(0xFFB98CFF), Color(0xFFD6BDFF), Color(0xFFA77BFF), sku: 'skin_aurora', price: r'$0.99'),
  Skin('gilded', 'Gilded', Color(0xFFFFD166), Color(0xFFFFE6A3), Color(0xFFFFC43D), sku: 'skin_gilded', price: r'$1.99'),
];

Skin skinById(String id) => kSkins.firstWhere((s) => s.id == id, orElse: () => kSkins.first);
