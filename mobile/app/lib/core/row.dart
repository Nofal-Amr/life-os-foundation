/// One row of a server table, as the server sends it. Unknown columns are kept.
typedef Item = Map<String, dynamic>;

double toDouble(Object? v) => switch (v) {
  num n => n.toDouble(),
  String s => double.tryParse(s) ?? 0,
  _ => 0,
};

double? toDoubleOrNull(Object? v) => v == null ? null : toDouble(v);

int? toInt(Object? v) => switch (v) {
  num n => n.round(),
  String s => num.tryParse(s)?.round(),
  _ => null,
};

/// A server timestamp in the phone's own time.
DateTime? toLocalTime(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

extension RowText on Item {
  String get id => this['id'] as String;
  String? text(String column) => this[column] as String?;

  /// The day part of a date column.
  String? day(String column) {
    final v = this[column] as String?;
    return v == null || v.length < 10 ? null : v.substring(0, 10);
  }

  /// "HH:mm" of a time column.
  String? clock(String column) {
    final v = this[column] as String?;
    return v == null || v.length < 5 ? null : v.substring(0, 5);
  }
}
