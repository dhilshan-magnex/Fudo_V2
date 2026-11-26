class UpdFlag {
  UpdFlag._();

  static const String field = 'updflag';
  static const int existing = 0;
  static const int added = 1;
  static const int updated = 2;

  static Map<String, Object?> loaded(
    Map<String, Object?> row, {
    required String clientType,
  }) => _withFlag(row, existing, clientType);

  static Map<String, Object?> newRow(
    Map<String, Object?> row, {
    required String clientType,
  }) => _withFlag(row, added, clientType);

  static Map<String, Object?> modified(
    Map<String, Object?> row, {
    required String clientType,
  }) => _withFlag(row, row[field] == added ? added : updated, clientType);

  static Map<String, Object?> saved(
    Map<String, Object?> row, {
    required String clientType,
  }) => _withFlag(row, existing, clientType);

  static List<Map<String, dynamic>> loadedRows(
    Iterable<Map<String, dynamic>> rows, {
    required String clientType,
  }) => rows
      .map((row) => Map<String, dynamic>.from(
        loaded(row, clientType: clientType),
      ))
      .toList();


  static Map<String, Object?> databaseValues(Map<String, Object?> row) =>
      Map<String, Object?>.from(row)..remove(field);

  static Map<String, Object?> _withFlag(
    Map<String, Object?> row,
    int flag,
    String clientType,
  ) {
    final result = Map<String, Object?>.from(row);
    if (clientType.trim() == '2') {
      result[field] = flag;
    } else {
      result.remove(field);
    }
    return result;
  }
}
