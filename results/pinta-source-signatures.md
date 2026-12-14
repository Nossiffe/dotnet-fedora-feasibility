# Pinta: do the upstream projects sign their sources?

The Packaging Guidelines say: where the upstream project publishes OpenPGP signatures of its
releases, the package SHOULD verify them in `%prep`, with `%{openpgpverify}`
([index.adoc, lines 277-280](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/index.adoc#L277-L280)
and [lines 315-343](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/index.adoc#L315-L343)).

I checked each source of the spec on 14 December 2026: the release assets on GitHub or SourceForge,
and the tags with `git fetch` and `git cat-file -p`.

| Source | Version in the spec | Tag on this commit | Signatures |
|---|---|---|---|
| Pinta | commit 3db2e26, after release 3.1.2 | none | Pinta signs its releases: release 3.1.2 has `pinta-3.1.2.tar.gz.asc` ([assets](https://github.com/PintaProject/Pinta/releases/expanded_assets/3.1.2)), and the tag [3.1.2](https://github.com/PintaProject/Pinta/releases/tag/3.1.2), by Cameron White, has an OpenPGP signature (key `5BDA30D0C2E985E598089E444CF80E80E77C5C35`). A commit between two releases has no signature. |
| gir.core | 0.9.0-preview.2 | 0.9.0-preview.2 (not annotated) | No signature: the assets are `.nupkg` and `.snupkg` files ([assets](https://github.com/gircore/gir.core/releases/expanded_assets/0.9.0-preview.2)). |
| gir-files | commit 520c994 | none | The repository has no tag. |
| Mono.Addins | commit 837c329 (1.4.2-alpha.4) | none | The last release is mono-addins-1.3 ([releases](https://github.com/mono/mono-addins/releases)). |
| Mono.Cecil | 0.10.1 | 0.10.1 (annotated, not signed) | No GitHub release for 0.10.1 ([releases](https://github.com/jbevain/cecil/releases)). |
| SharpZipLib | 1.3.3 | v1.3.3 (annotated, not signed) | No signature: the only asset is `SharpZipLib-v1.3.3.nupkg` ([assets](https://github.com/icsharpcode/SharpZipLib/releases/expanded_assets/v1.3.3)). |
| Tmds.DBus.Protocol | 0.95.2 | rel/0.95.2 (not annotated) | Not checked: I could not read the asset names of the release. |
| Tmds.DBus.Generator | 0.95.3 | rel/0.95.3 (not annotated) | Not checked: same. |
| OneOf | commit 6e02dbe | none | The repository has no tag. |
| Serilog | commit 5625030 (4.3.1) | none | A commit, not a release. |
| Serilog.Sinks.Console | commit b3cb1f0 (6.1.1) | none | A commit, not a release. |
| Clipper | `clipper_ver6.4.2.zip` | | No signature file on the SourceForge page ([files](https://sourceforge.net/projects/polyclipping/files/)). |

So today the spec has no signature to verify: the sources are commit archives, or releases without
signatures. Only Pinta signs its releases.

When the package moves to a release of Pinta, `pinta-<version>.tar.gz.asc` can be checked. But
`Source0` is the clean archive, made by `pinta-generate-tarball.sh`, so the signature of the
original archive can only be checked in that script, not in `%prep`. This is a question for the
review.
