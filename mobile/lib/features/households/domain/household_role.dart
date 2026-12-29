enum HouseholdRole {
  owner,
  member;

  String get apiValue => switch (this) {
    HouseholdRole.owner => 'owner',
    HouseholdRole.member => 'member',
  };

  String get displayLabel => switch (this) {
    HouseholdRole.owner => 'Owner',
    HouseholdRole.member => 'Member',
  };

  static HouseholdRole fromApiValue(String value) {
    return switch (value.toLowerCase()) {
      'owner' => HouseholdRole.owner,
      _ => HouseholdRole.member,
    };
  }
}
