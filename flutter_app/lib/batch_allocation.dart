const batchCountKeys = [
  'templates',
  'upper_templates',
  'lower_templates',
  'upper_aligners',
  'lower_aligners',
  'retainers'
];

// Entry i contains the quantities allocated before zero-based batch i.
List<Map<String, int>> batchOffsets(List batches) {
  final offsets = [
    {for (final key in batchCountKeys) key: 0}
  ];
  for (final batch in batches) {
    final counts = batch['quantities'] as Map?;
    offsets.add({
      for (final key in batchCountKeys)
        if (counts?[key] is int && offsets.last.containsKey(key))
          key: offsets.last[key]! + (counts![key] as int),
    });
  }
  return offsets;
}

String? alignerRange(String key, int? count, Map<String, int> allocated) {
  final prefix = const {'upper_aligners': 'U', 'lower_aligners': 'L'}[key];
  final start = allocated[key];
  if (prefix == null || count == null || count <= 0 || start == null) {
    return null;
  }
  return '$prefix${start + 1}–$prefix${start + count}';
}
