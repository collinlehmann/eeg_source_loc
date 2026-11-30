# Forward-model module

The forward module keeps the project boundary explicit:

```matlab
headmodel = eegsl.forward.build_headmodel(mesh, conductivity, cfg);
[linked, elecProjected] = eegsl.forward.link_sensors(headmodel, elec, cfg);
leadfield = eegsl.forward.build_leadfield(linked, elecProjected, sourcemodel, cfg);
```

The default engine is SimBio through FieldTrip. DUNEuro is a swappable adapter. The analytic engine is an explicit fast-turnaround seam and requires either a supplied lead field/head model or a custom callback; it does not silently invent a solver.

The cache decomposition is derived from inputs before computation; it never hashes
the stiffness or transfer outputs:

1. stiffness: stage fingerprint + mesh + conductivity + engine;
2. transfer: stiffness key + transfer-stage fingerprint + electrode geometry and,
   when present, the electrode channel transformation (`tra`);
3. lead field: transfer key + leadfield-stage fingerprint + source-space ID + orientation.

Populate `cfg.forward.cache_keys` with the result of
`eegsl.forward.forward_cache_keys(mesh, conductivity, elec, sourcemodel, cfg)`
before invoking the adapters to attach those stable identifiers to their outputs.

`link_sensors` brackets the transfer stage with wall-clock timing because it is the dominant FEM cost. No custom FEM assembly and no per-source FEM solves are implemented.

FieldTrip is required for the SimBio and DUNEuro paths. Missing dependencies produce
explicit errors. Dependency-free tests use FieldTrip stubs; a separate gated test
exercises a small sphere model when FieldTrip is installed.

FEM forward calculations always request free orientation from FieldTrip
(`fixedori='no'`). For `surface-normal`, the adapter requires source normals and
projects each free-orientation block as `H_i*n_i'`; FieldTrip's fixed-orientation
maximum-power selection is not used. An analytic adapter that returns already
projected one-column blocks must explicitly set
`cfg.forward.analytic.prenormal = true`.

FEM conductivity may be supplied as tissue-name/value pairs and is reordered to
`mesh.tissuelabel`; numeric vectors are accepted with an order-assumed warning.
Pass FieldTrip options under `cfg.forward.fieldtrip.vol_sens` and `.leadfield`.
The former uses name/value pairs; the latter reserves `grid`, `vol`, `sourcemodel`,
`headmodel`, `elec`, and `fixedori` for the adapter.

Always use the linked model and projected electrodes returned together by
`link_sensors`. The linked model carries an ID of the complete projected electrode
struct, including channel transformations; `build_leadfield` rejects missing or
mismatched pairings. `link_sensors` rejects already-linked models to prevent
relabeling an existing transfer with different electrodes. The link's
`info.projected_electrode_id` exposes the same ID; optionally set
`cfg.forward.transfer_electrode_id` to require an additional match.
Every field difference is a mismatch. MATLAB serialization can change between
releases, so a cached linked model may fail pairing after an upgrade; re-link it.
Never strip `eegsl_transfer_electrode_id` or cache a linked model without it.

| Engine | Upstream reuse behavior | Project protection |
|---|---|---|
| SimBio | Checks electrode labels and positions | Pairing stamp also checks the full struct |
| DUNEuro | Reuses `eeg_transfer` without an electrode check | Pairing stamp is the only electrode check |

These are upstream behaviors; verify the installed release.

## FieldTrip installation validation

Before SimBio lead fields, run `eegsl.forward.validate_fieldtrip_install(cfg)` on
each analysis machine with FieldTrip and SimBio on the path. It builds a small FEM
model from an indexed FieldTrip segmentation (`tissue` plus `tissuelabel`), doubles
its linked transfer matrix, and compares lead fields to detect reuse;
it also moves an electrode to detect silent stale reuse. Ambiguous results fail
closed. The result is stored in the session and, if enabled and configured, under
`cache.root`. Its key fingerprints MATLAB and FieldTrip versions and selected source
and SimBio implementation files; paths are not part of the key. It is not a proof
that every other file or environment dependency is unchanged. If `ft_version`
fails, its error is retained in the fingerprint record and a warning is emitted once
per distinct message; call
`eegsl.forward.fieldtrip_install_fingerprint('reset_warnings')` to reset that warning
history without probing the installation.

The default `cfg.forward.transfer_reuse_policy = 'require_validated'` requires a
passing record for the current fingerprint. `'allow_unvalidated'` warns and accepts
the possibility of multi-hour recomputation. Validation is never launched implicitly.
`check_transfer_guard` remains an informational source-layout diagnostic only.
Gate failures include available probe and error details. The session validation
status helper supports `snapshot` and `restore` actions so tests can leave existing
session records intact.
FieldTrip's
[reference](https://www.fieldtriptoolbox.org/reference/forward/ft_prepare_vol_sens)
documents the name/value signature; [bug 3442](https://bugzilla.fieldtriptoolbox.org/bug/3442)
and this [2019 discussion](https://mailman.science.ru.nl/pipermail/fieldtrip/2019-February/012830.html)
describe the historical recomputation issue. Current upstream source handles reuse
within `ft_prepare_vol_sens`; the installed version is checked by the probe.
