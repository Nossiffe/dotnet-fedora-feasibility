# Pinta: my answers to the checklist of fedora-review

fedora-review makes a checklist for the reviewer. In the report of Copr build 11478982
([pinta-copr-11478982-fedora-45-x86_64-review.txt](pinta-copr-11478982-fedora-45-x86_64-review.txt)),
the items marked `[ ]` are checked by hand. Here are my answers, for the spec of release 2
([pinta.spec at commit 0d1c40e](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec)). Release 2 only changes `%prep` and the comments of release 1
(Copr build 11478982).

## A problem that I found and fixed in release 2

The Packaging Guidelines say that prebuilt program binaries and libraries must be removed in
`%prep`, and that upstream must be asked to remove them
([what-can-be-packaged.adoc, lines 84-87](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/what-can-be-packaged.adoc#L84-L87)).
After `%prep` of release 1, the build folder had 104 prebuilt files, all in Mono.Cecil's test
folders (test assemblies, `.pdb` and `.mdb` files, and NUnit 2.6.2), and a `.DS_Store` file in
serilog-sinks-console. The build did not use them: `Mono.Cecil.csproj` only compiles the folders of
the library.

Release 2 removes them, and stops if a prebuilt file is left
([spec, lines 194-205](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L194-L205)). I have not asked Mono.Cecil upstream: these files are the
test data of its own tests.

## MUST items

| Item | Answer |
|---|---|
| Builds into binary RPMs | Release 1: in Copr for Fedora 45 and Rawhide, x86_64 and aarch64 (README, step 11). Release 2: with mock, on my computer ([log, lines 307-314](pinta-3db2e26-2-rpm-mock.log#L307-L314)). |
| Open-source license, legal requirements | Yes: the license review of step 10. The 33 icons from Paint.NET are not in `Source0` ([spec, lines 60-64](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L60-L64)). |
| License field matches the actual license | Yes: step 10 explains each license that licensecheck finds. |
| Licensing breakdown documented | Yes ([spec, lines 43-57](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L43-L57)). |
| Bundled libraries | 22 `Provides: bundled(nuget-…)` with their versions ([spec, lines 137-158](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L137-L158)). |
| Changelog in prescribed format | Yes: rpmlint finds no changelog problem (README, step 11). |
| Sources contain only permissible content | Yes after step 10, and no prebuilt binary in the build since release 2. |
| Development files in a -devel package | The only one, `pinta.pc` (for add-in developers), is removed ([spec, lines 291-292](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L291-L292)). |
| Nothing in `%doc` for runtime | `%doc` has only `readme.md` and `CHANGELOG.md` ([spec, line 309](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L309)). |
| Locales | `%find_lang` ([spec, line 295](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L295)) and `%files -f` ([line 307](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L307)). |
| Macros instead of hard-coded folders | Yes: `/usr` only appears in comments and in the changelog. |
| Package name | `pinta`, the name of the retired package. fedora-review says that the name exists: `rpms/pinta` (retired) and `flatpaks/pinta`. |
| No conflict | Not checked with a tool. The files are in `/usr/share/pinta`, or have Pinta's names. |
| FHS | `/usr/share/pinta`: Pinta's .NET assemblies are not specific to an architecture. The Mono guidelines use `/usr/lib/PACKAGENAME`. On the dotnet-sig list, Tom Deseyn would use `/usr/share` ([mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/4WBCCEV3VZ6UT27IYKLYDIZSKKDY42R2/)); Michael Cronenworth is not sure that it would pass the review and suggests a ticket to the Packaging Committee ([mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/HUIADCQSCZ6NQPXWV4FFHLMMCS5HBGXC/)); Tom then suggests to pick one and adjust after the review ([mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/OLAEI3ME6IYWKV7BTU73AK6JYA22LFJA/)). The choice is still open. |
| Rename: Obsoletes and Provides | Not a rename. |
| Requires correct and justified | `dotnet-runtime-10.0`, `gtk4 >= 4.18`, `libadwaita >= 1.8` (from Pinta's configure.ac) and `hicolor-icon-theme` (it owns the icon folders) ([spec, lines 130-135](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L130-L135)). |
| Spec legible, in American English | Yes. |
| systemd files | Not needed. |
| ExcludeArch | `ExclusiveArch: %{dotnet_arches} noarch`, the architectures that .NET runs on ([spec, lines 107-109](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L107-L109)). |
| Large documentation in -doc | Not needed: 2 files, about 50 KB. |

## SHOULD items

| Item | Answer |
|---|---|
| Ask upstream to include missing license texts | Pinta and Mono.Addins only name Apache-2.0 (step 10). Pinta: asked in [issue 2420](https://github.com/PintaProject/Pinta/issues/2420). Mono.Addins: not asked yet. |
| Provides and Requires are sane | Yes: the 22 `bundled(nuget-…)`, `application()`, `metainfo()`, `mimehandler()`, and the 4 Requires above. |
| Package functions as described | The user interface works in my tests (steps 5 and 11). More tests: see "Not done yet". |
| Latest version is packaged | A snapshot after the last release, 3.1.2. Pinta 3.1.2 targets net8.0, with other versions of GirCore, System.CommandLine and Tmds.DBus; this commit has Pinta pull request 2417 ([spec, lines 6-10](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L6-L10)). |
| No license text separate from upstream | Two are added: the text of Apache-2.0 (from Serilog's LICENSE) and System.CommandLine's LICENSE.md, because upstream does not ship them (step 10). |
| Patches link upstream or are justified | Each patch has a comment; all are Fedora-specific and not sent upstream ([spec, lines 87-104](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L87-L104)). |
| SourceX tarball generation documented | Yes, above `Source0` ([spec, lines 60-64](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L60-L64)). |
| gpgverify | No signature to verify today: the sources are commit archives, or releases without signatures. Only Pinta signs its releases ([pinta-source-signatures.md](pinta-source-signatures.md)). |
| Builds on all supported architectures | Yes: release 2 builds in Copr on x86_64, aarch64, ppc64le and s390x, for Fedora 45 and Rawhide (README, step 11, build 11479367). |
| `%check` present, tests pass | `%check` validates the desktop file and the AppStream file, and runs `Pinta.dll --version`. Pinta's unit tests are not run: they need NUnit, NUnit3TestAdapter and Microsoft.NET.Test.Sdk, which this spec does not build ([spec, lines 298-304](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0d1c40eef3dafae5f0a562c7f9d1e2ff4e080c22/packaging/pinta/pinta.spec#L298-L304)). |
| Preserve timestamps | In the RPM of build 11478982, 273 files have the date of the changelog entry (12 December 2026, 00:00 UTC). The 8 others are older and keep their date: 7 license files copied with `cp -p`, and `System.CommandLine.dll`. |
