# Verdict server recovery

Keep the [recovery contract](REFERENCE.md#gpu-failure-recovery) consistent across Decider, Clef 2 and future models.
Apply these rules when changing the server, model defaults, configuration or restart logic.

1. Check Metal completion before reporting readiness or returning scores. Reserve exit 75 for confirmed startup GPU memory exhaustion. Use 76 for other compute failures, including serving and wake. Fail pending requests without scores.
2. Coordinate atomic config writes. For automatic changes, compare the stored config with the expected version inside the write. Reload after a conflict and preserve manual settings.
3. Bind a failed runtime size to its model path. Respect this ceiling for automatic recommendations. Clear it on a model change. Only lower recognized automatic sizes for a catalog model with a smaller tier.
4. Bound compute restarts with backoff. Keep the count across rapid exit 76 failures, even after brief ready states. Allow three automatic restarts per sequence. Preserve the documented reset conditions for stable runs, other exits and explicit restarts.

Run `Scripts/check.sh` before a pull request. Run `Scripts/test.sh` for supervisor and config changes. For server changes, run the [build and recovery checks](REFERENCE.md#build-from-source).
Verify startup, serving and wake failures. Check that the production binary excludes fault injection.
Describe standalone server behavior separately from recovery managed by the Mac app.
