import '../core/api_client.dart';

/// One entry of an admin-managed list: a ticket type or a library category.
class Category {
  const Category(this.id, this.key, this.name, {this.builtin = false, this.uses});
  final String id;
  final String key; // stored on tickets / library items
  final String name; // shown to people (admin can rename)
  final bool builtin;
  final int? uses;

  factory Category.fromJson(Map j) => Category(
        j['id'].toString(),
        j['key'] as String,
        j['name'] as String,
        builtin: j['builtin'] == true,
        uses: (j['uses'] as num?)?.toInt(),
      );
}

/// Ticket types ('ticket_type') and library categories ('library'), loaded from
/// the server and kept in memory so labels can be shown without waiting.
class Categories {
  static const ticketTypes = 'ticket_type';
  static const library = 'library';
  static const qrCode = 'qr_code';

  static final Map<String, List<Category>> _cache = {};

  static Future<List<Category>> load(String group, {bool force = false}) async {
    if (!force && _cache[group] != null) return _cache[group]!;
    final res = await ApiClient.instance.get('/categories', query: {'group': group});
    final list = [for (final c in res['categories'] as List) Category.fromJson(c as Map)];
    _cache[group] = list;
    return list;
  }

  /// Loads both lists in the background (after login).
  static void warmUp() {
    load(ticketTypes, force: true).ignore();
    load(library, force: true).ignore();
  }

  /// Name for a key, e.g. 'site_visit' -> 'Site visit'. Works before loading too.
  static String nameOf(String group, String? key) {
    if (key == null || key.isEmpty) return '';
    for (final c in _cache[group] ?? const <Category>[]) {
      if (c.key == key) return c.name;
    }
    final words = key.replaceAll('_', ' ');
    return words[0].toUpperCase() + words.substring(1);
  }
}
