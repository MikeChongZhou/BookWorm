# BookWorm maintenance patch over llamadart 0.28.0 (MIT)

Only the upstream lib/, hook/, pubspec and license/docs are vendored. No native
binaries or model weights are committed. Apple companion and native ABI pins
remain unchanged.

Changes:
- iOS whole-process getrusage CPU governor, controlled by native lifecycle policy.
- Before/after-decode accounting in LlamaCppService; iOS background decode uses
  one thread and prompt calls of at most 8 tokens.
- Token-loop waits retain the context, KV cache and sampler; no cancellation or
  model reload is used to throttle. UI/audio isolates are never slept.
- Metrics are metadata only. Other platforms and foreground inference stay on
  the original path. Background sleep is excluded from the app's stall timer.

Upstream: https://github.com/leehack/llamadart (published 0.28.0 archive).
Preserve LICENSE when redistributing. Review these changes when upgrading.

Diagnostic extension: reset per-generation metadata before prompt evaluation,
count each non-EOG sampled token in the ordinary non-speculative inference loop,
and record its UTC time. Metadata is throttled to one write/second and flushed
when the worker releases cancellation state. This telemetry is enabled outside
iOS too, independently of the iOS-only CPU governor. It contains no token IDs,
prompt text or generated content; BookWorm rejects stale PID/generation data.
