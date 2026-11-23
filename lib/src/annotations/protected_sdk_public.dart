/// Marks a declaration as part of the protected SDK's public API boundary.
///
/// When `api.annotation` is set in `protector.yaml` (for example,
/// `annotation: ProtectedSDKPublic`), the analyzer treats members carrying
/// this annotation as public API, even if they live under `lib/src/` or would
/// otherwise be excluded by naming conventions.
///
/// The generated stubs re-emit this annotation so consumers see the same
/// public boundary.
class ProtectedSDKPublic {
  const ProtectedSDKPublic();
}
