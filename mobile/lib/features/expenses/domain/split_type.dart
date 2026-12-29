enum SplitType {
  equal,
  custom,
  percentage;

  String get apiValue => switch (this) {
    SplitType.equal => 'equal',
    SplitType.custom => 'custom',
    SplitType.percentage => 'percentage',
  };

  String get displayLabel => switch (this) {
    SplitType.equal => 'Equal',
    SplitType.custom => 'Custom',
    SplitType.percentage => 'Percentage',
  };

  static SplitType fromApiValue(String value) {
    return switch (value.toLowerCase()) {
      'custom' => SplitType.custom,
      'percentage' => SplitType.percentage,
      _ => SplitType.equal,
    };
  }
}
