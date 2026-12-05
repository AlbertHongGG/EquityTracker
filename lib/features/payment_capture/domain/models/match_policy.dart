enum MatchPolicy {
  packageOrTitle('packageOrTitle'),
  packageAndTitle('packageAndTitle');

  final String wireValue;
  const MatchPolicy(this.wireValue);

  static MatchPolicy fromWireValue(String? raw) {
    return MatchPolicy.values.firstWhere(
      (policy) => policy.wireValue == raw,
      orElse: () => MatchPolicy.packageOrTitle,
    );
  }
}
