// ignore_for_file: unnecessary_type_name_in_constructor
// Backported from _fe_analyzer_shared for the vendored kernel package.
enum Importability {
  always(value: 'always'),
  withFlag(value: 'with_flag'),
  never(value: 'never');

  final String value;

  Importability({required this.value});

  static Importability? fromJson(Object? value) {
    if (value is! String) return null;
    if (value == always.value) return always;
    if (value == withFlag.value) return withFlag;
    if (value == never.value) return never;
    return null;
  }
}
