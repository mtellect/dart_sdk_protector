// ignore_for_file: unnecessary_type_name_in_constructor
// Backported from _fe_analyzer_shared for the vendored kernel package.
enum Variance {
  unrelated(keyword: ''),
  covariant(keyword: 'out'),
  contravariant(keyword: 'in'),
  invariant(keyword: 'inout');

  final String keyword;

  Variance({required this.keyword});

  factory Variance.fromEncoding(int encoding) => values[encoding];

  factory Variance.fromKeywordString(String keywordString) {
    if (keywordString == 'in') return contravariant;
    if (keywordString == 'inout') return invariant;
    if (keywordString == 'out') return covariant;
    if (keywordString == 'unrelated') return unrelated;
    throw ArgumentError('Invalid keyword string for variance: $keywordString');
  }

  bool get isContravariant => this == contravariant;
  bool get isCovariant => this == covariant;
  bool get isInvariant => this == invariant;
  bool get isUnrelated => this == unrelated;

  Variance combine(Variance other) {
    if (isUnrelated || other.isUnrelated) return unrelated;
    if (isInvariant || other.isInvariant) return invariant;
    return this == other ? covariant : contravariant;
  }

  bool greaterThanOrEqual(Variance other) {
    if (isUnrelated) return true;
    if (isCovariant) return other.isCovariant || other.isInvariant;
    if (isContravariant) return other.isContravariant || other.isInvariant;
    return other.isInvariant;
  }

  Variance meet(Variance other) {
    return Variance.fromEncoding(index | other.index);
  }
}
