# Building Pinta on Fedora without network: my tests

I wanted to know if a .NET app like [Pinta](https://github.com/PintaProject/Pinta) can be packaged
for Fedora. Fedora builds packages without network
([Build Time Network Access](https://docs.fedoraproject.org/en-US/packaging-guidelines/#_build_time_network_access)),
and its [Packaging Guidelines](https://docs.fedoraproject.org/en-US/packaging-guidelines/) do not allow
pre-built binaries ("No inclusion of pre-built binaries or libraries"). NuGet packages are
pre-built binaries.

Pinta uses 23 NuGet packages ([pinta-licenses.csv](results/pinta-licenses.csv)): 14 from GirCore,
and 9 others. I test, in Fedora 45 containers, with the .NET SDKs packaged by Fedora:

1. Step 1 (7 December 2026): can Pinta build without network, if its NuGet packages are copied to a
   local folder first? Can some of these packages be rebuilt from source, with the same result as on
   nuget.org?
2. Step 2 (8 December 2026): can the 9 packages outside GirCore be rebuilt from source with
   Fedora's packages only, without nuget.org?
3. Step 3 (8 December 2026): can the 14 GirCore packages be rebuilt with Fedora's packages only,
   including GirTool, the tool that generates their code?
4. Step 4 (8 December 2026): does Pinta build from all these rebuilt packages, with the same result
   as with the packages from nuget.org?
5. Step 5 (8 December 2026): does the user interface of this Pinta work?
6. Step 6 (8 December 2026): can all of this be one RPM package, built with mock and without
   network?
7. Step 7 (9 December 2026): does this RPM package build in Copr, for Fedora 45 and Rawhide?
8. Step 8 (9 December 2026): can the RPM package be noarch? Is it the same when it is built on
   x86_64 and on aarch64?
9. Step 9 (10 December 2026): which icons of Pinta come from Paint.NET? And can Pinta's files go
   into `/usr/share/pinta` instead of `/usr/lib/pinta`?
10. Step 10 (11 December 2026): the license review, with Fedora's rules, and release 6 in Copr.
11. Step 11 (12 December 2026): Pinta pull request 2417 is merged. A newer commit of Pinta, in
    `/usr/share/pinta`, with Fedora's version format for snapshots, and in Copr.
12. Step 12 (17 December 2026): can the spec build without Fedora's internal packages
    `dotnet-sdk-10.0-source-built-artifacts` and `dotnet-sdk-11.0-source-built-artifacts`?
    Release 4 and release 5 of the spec, and Fedora's sharpziplib.

## Step 1 (7 December 2026)

- Pinta builds without network, using only a local folder with its 23 NuGet packages.
  0 errors, no native library. Log: [pinta-test.log](results/pinta-test.log)
- SharpZipLib 1.3.3, rebuilt from its source commit, has the same values as the DLL on nuget.org,
  except the IL size (10 bytes less). Log: [pinta-test.log](results/pinta-test.log)
- GirCore gives 14 of the 23 packages, and most of its code is generated. Without network, its
  generator builds, regenerates GLib from the GIR files (766 files), and GLib-2.0 builds. The rebuilt
  DLL has the same values as the one on nuget.org, IL size included.
  Logs: [gircore-test.log](results/gircore-test.log), [gircore-glib-comparison.txt](results/gircore-glib-comparison.txt)

These values come from the first version of the comparison tool, which compared only the names of
the public methods (see [About the comparison](#about-the-comparison)).

| DLL | Types | Methods | IL bytes | Public members | Public surface |
|---|---|---|---|---|---|
| SharpZipLib, nuget.org | 156 | 1402 | 93973 | 946 | `904492F4FDDCC666` |
| SharpZipLib, rebuilt | 156 | 1402 | 93963 | 946 | `904492F4FDDCC666` |
| GLib-2.0, nuget.org | 1224 | 8601 | 180491 | 7136 | `139C1659BAD6BAE6` |
| GLib-2.0, rebuilt | 1224 | 8601 | 180491 | 7136 | `139C1659BAD6BAE6` |

## Step 2: the 9 packages outside GirCore, with Fedora's packages only (8 December 2026)

System.CommandLine 3.0.0 is already in Fedora's packages ([list, line 600](results/fedora45-source-built-packages.txt#L600)). The test rebuilds
the 8 other packages for net10.0, without network. nuget.org is never used: the only package sources
are

- the 713 NuGet packages inside two Fedora 45 packages,
  [dotnet-sdk-10.0-source-built-artifacts](https://packages.fedoraproject.org/pkgs/dotnet10.0/dotnet-sdk-10.0-source-built-artifacts/) 10.0.115-1.fc45
  and [dotnet-sdk-11.0-source-built-artifacts](https://packages.fedoraproject.org/pkgs/dotnet11.0/dotnet-sdk-11.0-source-built-artifacts/) 11.0.100-1.fc45
  ([list](results/fedora45-source-built-packages.txt)),
- the 2 packages inside Fedora's .NET SDK (`/usr/lib64/dotnet/library-packs`),
- Mono.Cecil and SharpZipLib, which the test rebuilds first, because other libraries need them.

Fedora describes these two packages as internal packages for building the .NET SDK (for example:
"Internal package for building .NET 10.0 Software Development Kit"). I use them here to see which
packages Fedora already builds from source. I do not know yet if an app package may use them.

Results (log: [pinta-deps-fedora-only.log](results/pinta-deps-fedora-only.log)):

| Package | Build | Public API, compared with nuget.org | Packages used |
|---|---|---|---|
| Mono.Cecil 0.10.1 | OK | same | none |
| SharpZipLib 1.3.3 | OK | same | none |
| ParagonClipper 6.4.2 | OK | same | none |
| Mono.Addins 1.4.2-alpha.4 | OK | same | none |
| Mono.Addins.CecilReflector 1.4.2-alpha.4 | OK | same | Mono.Cecil, rebuilt here |
| Mono.Addins.Setup 1.4.2-alpha.4 | OK | same | SharpZipLib, rebuilt here |
| Tmds.DBus.Protocol 0.95.2 | OK | same | 2 from Fedora |
| Tmds.DBus.Generator 0.95.3, for netstandard2.0 | **failed** | - | 6 packages are not in Fedora |
| Tmds.DBus.Generator 0.95.3, for net10.0 | OK | same | 2 from Fedora |

"Same" means that all the public and protected types, methods and fields have the same full
signatures as in the DLL on nuget.org.

The patches are small, and only in project files ([list](results/pinta-deps-fedora-only.log#L14-L25)):

- I removed the `global.json` of Mono.Addins, which asks for the .NET 5 SDK
  ([global.json](https://github.com/mono/mono-addins/blob/837c3290113fde43d7bc2a9b390d533bb3a5fbed/global.json)).
- ParagonClipper is built from `clipper.cs` of
  [Clipper 6.4.2](https://sourceforge.net/projects/polyclipping/files/clipper_ver6.4.2.zip/download),
  with a minimal SDK project file: the archive only has an old .NET Framework project.
- I removed the PackageReferences that net10.0 does not need. The build works without them, and
  the public API stays the same.
- I removed Microsoft.SourceLink.GitHub. Source Link is part of the .NET SDK since .NET 8
  ([dotnet/sourcelink](https://github.com/dotnet/sourcelink#using-source-link-in-net-projects)).
- In Tmds.DBus.Generator, I set Microsoft.CodeAnalysis.CSharp to the version of the C# compiler in
  Fedora's SDK, and removed Microsoft.CodeAnalysis.Analyzers, which only checks the generator's own
  code.

For Tmds.DBus.Protocol, NuGet used System.IO.Pipelines 10.0.15 from Fedora instead of 8.0.0
(warning NU1603, [log, line 68](results/pinta-deps-fedora-only.log#L68)), without a patch.

### Tmds.DBus.Generator

The published package targets netstandard2.0. With Fedora's packages, this build fails: 6 packages
are not there ([log, lines 70-76](results/pinta-deps-fedora-only.log#L70-L76)): NETStandard.Library, System.Buffers, System.Memory,
System.Numerics.Vectors, System.Runtime.CompilerServices.Unsafe, System.Threading.Tasks.Extensions.

Built for net10.0, the generator works. The test checks it like this: it compiles Pinta's two D-Bus
files, the way [Pinta.csproj](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta/Pinta.csproj#L25-L26)
does, with code that calls the generated proxies the way
[NewScreenshotAction.cs](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta/Actions/File/NewScreenshotAction.cs#L139-L190)
does. It does this once with the published generator, and once with the rebuilt one. Both work, and
they generate exactly the same code ([log, lines 91-94](results/pinta-deps-fedora-only.log#L91-L94)).

GirCore already builds its own source generators for net10.0
([GirCore.Integrations.props](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/properties/GirCore.Integrations.props#L4-L11)).

## Step 3: GirCore, with Fedora's packages only (8 December 2026)

The test uses gir.core at the commit recorded in the published 0.9.0-preview.2 packages, and the
gir-files commit used with it ([log, lines 388-390](results/gircore-libs-fedora-only.log#L388-L390)). The package sources are the same
as in step 2. The logs call the two parts "step A" and "step B".

### Step 3A: the 14 libraries

- GirTool generates the C# code from the 29 GIR files listed in
  [GenerateLibs.fsx](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/scripts/GenerateLibs.fsx#L12-L40): 15053 files
  ([log, lines 423-425](results/gircore-libs-fedora-only.log#L423-L425)). In this step, GirTool itself is still built from nuget.org
  packages ([log, lines 391-399](results/gircore-libs-fedora-only.log#L391-L399)). Step 3B removes them.
- Then, without network, the test builds the 14 libraries for net10.0, and the 2 source generators
  that the GObject-2.0 and Gtk-4.0 packages include. All 16 have the same public API as the
  published packages. The numbers of types, methods and IL bytes are also the same
  ([log, lines 432-519](results/gircore-libs-fedora-only.log#L432-L519), [summary](results/gircore-libs-fedora-only.log#L524-L541)).
- The only packages used are Microsoft.CodeAnalysis.Common and Microsoft.CodeAnalysis.CSharp
  5.0.0-2.26529.108 from Fedora, for the source generators.
- One patch: the generators ask for Microsoft.CodeAnalysis.CSharp 5.0.0
  ([GirCore.Integrations.props](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/properties/GirCore.Integrations.props#L29)). Fedora has
  5.0.0-2.26529.108 and 5.12.0-1.26529.118 ([list, lines 119-120](results/fedora45-source-built-packages.txt#L119-L120)). The test
  sets 5.0.0-2.26529.108, the version of the C# compiler in Fedora's .NET 10 SDK ([log, line 427](results/gircore-libs-fedora-only.log#L427)).

### Step 3B: GirTool

GirTool targets net11.0 ([GirCore.Tooling.props](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/properties/GirCore.Tooling.props#L4)). With
Fedora's packages:

- Microsoft.CodeAnalysis.CSharp: GirTool asks for 5.0.0
  ([Generator.csproj](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/src/Generation/Generator/Generator.csproj#L7)). The test sets
  5.12.0-1.26529.118, the version of the C# compiler in Fedora's .NET 11 SDK
  ([log, line 39](results/girtool-fedora-only.log#L39)).
- System.CommandLine: GirTool asks for 2.0.0-beta4.22272.1
  ([GirTool.csproj](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/src/Generation/GirTool/GirTool.csproj#L8)). Fedora has 2.0.15 and 3.0.0
  ([list, lines 599-600](results/fedora45-source-built-packages.txt#L599-L600)), and the API changed after 2.0.0-beta4
  ([migration guide](https://learn.microsoft.com/en-us/dotnet/standard/commandline/migration-guide-2.0.0-beta5)). I ported GirTool's command line code to 2.0.15:
  [0002-system-commandline-2.0.patch](scripts/gircore-libs/patches/0002-system-commandline-2.0.patch).
- StrongInject ([GirLoader.csproj](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/src/Generation/GirLoader/GirLoader.csproj#L7)) is not in
  Fedora. I replaced it with plain code that creates the same objects:
  [0001-replace-stronginject.patch](scripts/gircore-libs/patches/0001-replace-stronginject.patch).
- OneOf ([GirLoader.csproj](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/src/Generation/GirLoader/GirLoader.csproj#L8)), Serilog and
  Serilog.Sinks.Console ([GirCore.Logging.props](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/properties/GirCore.Logging.props#L4-L5)) are
  not in Fedora. The test rebuilds them from their source commits ([log, lines 3-5](results/girtool-fedora-only.log#L3-L5)), with
  small patches that remove PackageReferences not needed with net10.0 or the .NET SDK ([log, lines 13-15](results/girtool-fedora-only.log#L13-L15)).
  They have the same public API as on nuget.org ([log, lines 16-35](results/girtool-fedora-only.log#L16-L35)).

GirTool then builds with 3 packages from Fedora and the 3 rebuilt ones
([log, lines 40-48](results/girtool-fedora-only.log#L40-L48)). It generates exactly the same 15053 files as in step 3A
([log, lines 49-51](results/girtool-fedora-only.log#L49-L51)).

The two GirTool patches change GirTool's own code, not the libraries. A Fedora package would have to
carry them.

## Step 4: Pinta, from all the rebuilt packages (8 December 2026)

Without network, the test packs the 22 rebuilt packages, with the same IDs and versions as on
nuget.org, so Pinta's project files do not change ([log, lines 25-46](results/pinta-from-source-fedora-only.log#L25-L46)). Then it builds
Pinta (same commit as in step 1) twice, with Fedora's .NET 10 SDK 10.0.115:

- with the 23 packages from nuget.org (downloaded before, with network), to compare;
- with Fedora's packages and the rebuilt packages only.

Results (log: [pinta-from-source-fedora-only.log](results/pinta-from-source-fedora-only.log)):

| Check | Result |
|---|---|
| Build with Fedora's and the rebuilt packages | OK, no patch to Pinta ([lines 49-50](results/pinta-from-source-fedora-only.log#L49-L50)) |
| Packages used | 22 rebuilt here, and System.CommandLine 3.0.0 from Fedora ([lines 51-74](results/pinta-from-source-fedora-only.log#L51-L74)) |
| Code generated during the build | identical, 70 files ([lines 75-82](results/pinta-from-source-fedora-only.log#L75-L82)) |
| Public API of Pinta's 8 assemblies | same ([lines 83-91](results/pinta-from-source-fedora-only.log#L83-L91)) |
| `Pinta --version` | same output for both builds ([lines 92-94](results/pinta-from-source-fedora-only.log#L92-L94)) |

The generated code comes from the GirCore generators, Tmds.DBus.Generator (built for net10.0, see
step 2) and two generators of the .NET SDK.

Limits:

- The GirCore libraries are built from the code generated in step 3A. Step 3B shows that the GirTool
  built with Fedora's packages generates the same files.
- The rebuilt packages only contain net10.0 assemblies. The published GirCore packages also have
  net11.0 ([GirCore.Libraries.props](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/properties/GirCore.Libraries.props#L4)).
- This step only runs `Pinta --version`. Step 5 tests the user interface.
- Both SDKs are installed in the test image. To build with the .NET 10 SDK, the test writes a
  `global.json` and runs `dotnet` from its folder: the `dotnet` command looks for `global.json` from
  the current folder, not from the project folder
  ([global.json overview](https://learn.microsoft.com/en-us/dotnet/core/tools/global-json)). The
  native launcher then comes from the SDK's `packs` folder
  (Microsoft.NETCore.App.Host.fedora.45-x64, [line 19](results/pinta-from-source-fedora-only.log#L19)), with no NuGet package.

## Step 5: Pinta's user interface (8 December 2026)

[test-pinta-gui.sh](scripts/test-pinta-gui.sh) starts the Pinta built in step 4 with the rebuilt
packages. It runs in a Fedora 45 container that only has the .NET 10 runtime (no SDK), GTK 4 and
libadwaita ([log, lines 31-34](results/pinta-gui.log#L31-L34)). The container has no network, Pinta's folder is
read-only like an installed package, and the window is shown on my Windows 11 desktop with WSLg (X11).

I checked by hand, in two runs:

- the window, the menus, the icons and the text show correctly;
- the paintbrush, the rectangle, the text tool and the "Add Noise" effect work;
- I saved the image in a folder mounted from the host, closed it and opened it again: the drawing is
  the same. The saved files are JPEG images, 800x600 (checked with the `file` command);
- Pinta closes with exit code 0 ([log, line 47](results/pinta-gui.log#L47)).

The log is from the second run. After it, I added the `rpm` mode of step 6 to the script.

Limits:

- I only tried a few tools, one effect and one file format.
- GTK draws with the CPU: the container has no access to the GPU ([log, lines 40-41](results/pinta-gui.log#L40-L41)).
- The container has no D-Bus session ([log, line 43](results/pinta-gui.log#L43)). Features that use D-Bus were not
  tested, for example the screenshot, which uses the desktop portal
  ([NewScreenshotAction.cs](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta/Actions/File/NewScreenshotAction.cs#L139-L141)).

## Step 6: an RPM package (8 December 2026)

[pinta.spec](packaging/pinta/pinta.spec) builds Pinta and the NuGet packages of steps 2 to 4 from
source, in one RPM. This step tests release 1 of the spec. The spec links below point to that
version, and step 7 lists what changed after it. Its folder, [packaging/pinta](packaging/pinta), also has:

- [build-dependencies.sh](packaging/pinta/build-dependencies.sh): it builds the packages in order,
  into a local package source, like the scripts of steps 2 to 4. It also builds OneOf, Serilog and
  Serilog.Sinks.Console, only for GirTool: Pinta does not use them
  ([step 4 log, lines 51-74](results/pinta-from-source-fedora-only.log#L51-L74)).
- 8 patch files, with the changes of steps 2 and 3 to the source files. Each patch gives its reason
  at the top. The other changes of steps 2 and 3 (removing the `global.json` of Mono.Addins, setting
  package versions) are in the spec and in build-dependencies.sh.
- [Clipper.csproj](packaging/pinta/Clipper.csproj), the project file for ParagonClipper (step 2).

The spec:

- downloads the source archives of the commits used in steps 1 to 4 (12 sources);
- uses only two package sources: Fedora's source-built packages, from the two
  `-source-built-artifacts` packages in BuildRequires, and the packages it builds
  ([spec, lines 181-190](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/31006ebe5569a8e5dd170c9538f3c79e9b8114f5/packaging/pinta/pinta.spec#L181-L190));
- builds Pinta with Pinta's autotools files (`configure`, `make`, `make install`). A `global.json`
  in Pinta's folder is enough to use the .NET 10 SDK ([spec, lines 169-178](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/31006ebe5569a8e5dd170c9538f3c79e9b8114f5/packaging/pinta/pinta.spec#L169-L178));
- asks for dotnet-runtime-10.0, gtk4 and libadwaita at run time, with the versions of Pinta's
  [configure.ac](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/configure.ac#L50-L51)
  ([spec, lines 91-94](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/31006ebe5569a8e5dd170c9538f3c79e9b8114f5/packaging/pinta/pinta.spec#L91-L94));
- lists 22 NuGet packages with `Provides: bundled(nuget-...)`
  ([spec, lines 96-117](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/31006ebe5569a8e5dd170c9538f3c79e9b8114f5/packaging/pinta/pinta.spec#L96-L117)): the packages that Pinta uses in
  step 4 ([log, lines 51-74](results/pinta-from-source-fedora-only.log#L51-L74)), without
  Tmds.DBus.Generator, which only runs during the build;
- checks the .desktop and AppStream files, and runs `Pinta --version`
  ([spec, lines 225-229](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/31006ebe5569a8e5dd170c9538f3c79e9b8114f5/packaging/pinta/pinta.spec#L225-L229)).

The version is `3.2~20261201git4152e12`: the commit is not a release, and `Pinta --version` gives 3.2.

### Build with mock

[test-pinta-rpm.sh](scripts/test-pinta-rpm.sh) runs in a privileged Fedora 45 container (mock makes
a chroot). spectool downloads the 12 sources ([log, lines 35-47](results/pinta-rpm-mock.log#L35-L47)),
rpmbuild makes the source RPM, and mock 6.9 rebuilds it with `--isolation=simple` (a plain chroot).
mock installs the BuildRequires from Fedora's repositories
([installed packages, lines 528-532](results/pinta-rpm-mock-installed-packages.log#L528-L532)).
Mock is the tool that [Copr](https://docs.copr.fedorainfracloud.org/user_documentation/reproducing_builds.html)
and [Koji](https://docs.fedoraproject.org/en-US/package-maintainers/Using_the_Koji_Build_System/)
use to build packages.

Results:

| Check | Result |
|---|---|
| mock build | OK, 6 minutes 32 seconds ([log, lines 298-305](results/pinta-rpm-mock.log#L298-L305)) |
| NuGet packages built | 25: the 22 of step 4, and 3 for GirTool. None missing ([summary, lines 11-38](results/pinta-rpm-mock-build-summary.log#L11-L38)) |
| Pinta's build | .NET SDK 10.0.115, net10.0 ([summary, lines 39-42](results/pinta-rpm-mock-build-summary.log#L39-L42)) |
| `%check` | .desktop and AppStream files OK, `--version` gives 3.2 ([summary, lines 44-49](results/pinta-rpm-mock-build-summary.log#L44-L49)) |
| Errors, mentions of nuget.org in the build log | none ([summary, line 3](results/pinta-rpm-mock-build-summary.log#L3)) |
| RPM installed with dnf in a new Fedora 45 container | 312 files, `pinta --version` gives 3.2 ([log, lines 306-314](results/pinta-rpm-mock.log#L306-L314)) |

The full build log of mock is [pinta-rpm-mock-build.log.gz](results/pinta-rpm-mock-build.log.gz)
(14784 lines). [pinta-rpm-mock-build-summary.log](results/pinta-rpm-mock-build-summary.log) has its
main lines, with their line numbers, and the command that made it.

### Build without network

I do not know if mock removed the network in my container: `mock --debug-config` did not show its
`rpmbuild_networking` setting ([log, lines 51-52](results/pinta-rpm-mock.log#L51-L52)). So
[test-pinta-rpm-offline.sh](scripts/test-pinta-rpm-offline.sh) rebuilds the same source RPM with
rpmbuild, in a container started with `--network none`. The BuildRequires are installed before,
when the image is built (`dnf builddep`, [log, line 392](results/pinta-rpm-offline.log#L392)).

- api.nuget.org cannot be reached from the container ([log, line 1969](results/pinta-rpm-offline.log#L1969)).
- rpmbuild works ([log, lines 1968-2002](results/pinta-rpm-offline.log#L1968-L2002)).
- This RPM has the same file list (312 lines), Requires (9) and Provides (52) as the RPM built by
  mock ([log, lines 2003-2006](results/pinta-rpm-offline.log#L2003-L2006)).

### User interface, from the RPM

`test-pinta-gui.sh docker rpm` is the test of step 5, with the RPM. dnf installs it in a new
Fedora 45 container, with the packages it needs: 294 packages in all
([log, line 340](results/pinta-rpm-gui.log#L340)), with the .NET 10 runtime and no SDK
([log, lines 71-73](results/pinta-rpm-gui.log#L71-L73)). Versions in the container:
[log, lines 1087-1091](results/pinta-rpm-gui.log#L1087-L1091). Pinta starts with the `pinta`
command.

I checked by hand, in one run:

- the window, the menus, the icons and the text show correctly;
- the paintbrush, the rectangle, the text tool and the "Add Noise" effect work;
- Pinta closes with exit code 0 ([log, line 1104](results/pinta-rpm-gui.log#L1104)).

### Limits

- This spec is a test, not a package for review. I did not run rpmlint.
- I did not review the licenses in detail. After the runs above, I added CC-BY-3.0 to the License
  tag: Pinta's readme says that the Silk and Fugue icons use this license
  ([readme.md, lines 23-32](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/readme.md?plain=1#L23-L32)). The same lines say that some
  icons come from Paint.NET 3.0, under the MIT license, and Paint.NET's license has an exception
  for its logo and icon artwork ([license-pdn.txt, lines 5-7](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/license-pdn.txt#L5-L7)). I
  did not check this. I also changed some comments in the spec and in the scripts, and the
  explanations at the top of 4 patches. These changes do not change the build.
- The build needs both .NET SDKs (10 for Pinta, 11 for GirTool) and the two `-source-built-artifacts`
  packages. These two use 2.2 GB once installed
  ([installed packages, lines 531-532](results/pinta-rpm-mock-installed-packages.log#L531-L532), third column).
- Only x86_64.
- The user interface test has the same limits as in step 5.
- Not built in Koji. For Copr, see step 7.

## Step 7: Copr (9 December 2026)

[Copr](https://copr.fedorainfracloud.org/) builds RPM packages with mock and publishes them as a
repository. [My Copr project](https://copr.fedorainfracloud.org/coprs/nossiffe/pinta-from-source/) builds the source RPM of step 6 for Fedora 45 and for
Rawhide, on x86_64, with "Enable internet access during builds" off, and runs fedora-review after
each build.

### First build: release 1

[Build 11463905](https://copr.fedorainfracloud.org/coprs/nossiffe/pinta-from-source/build/11463905/) works on both Fedora versions. fedora-review
([review](results/pinta-copr-11463905-fedora-45-review.txt)) finds three things to fix:

- rpmlint: 22 errors, all the same. The DLLs that come from the NuGet packages are installed with
  mode 744 ([review, lines 199-221](results/pinta-copr-11463905-fedora-45-review.txt#L199-L221)).
- The icon folders have no owner ([review, lines 73-74](results/pinta-copr-11463905-fedora-45-review.txt#L73-L74)).
- The License tag is not complete. In the files that go into the RPM, I found two more licenses:
  - Pinta's icons also come from Google Material Icons (Apache-2.0) and from GIMP (CC-BY-4.0)
    ([icons readme.md, lines 9-24](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta.Resources/icons/hicolor/scalable/readme.md?plain=1#L9-L24)).
  - One file of Mono.Addins.Setup is under Apache-2.0
    ([WebRequestHelper.cs, lines 10-13](https://github.com/mono/mono-addins/blob/837c3290113fde43d7bc2a9b390d533bb3a5fbed/Mono.Addins.Setup/Mono.Addins.Setup/WebRequestHelper.cs#L10-L13)),
    and the project compiles all its .cs files
    ([Mono.Addins.Setup.csproj, line 1](https://github.com/mono/mono-addins/blob/837c3290113fde43d7bc2a9b390d533bb3a5fbed/Mono.Addins.Setup/Mono.Addins.Setup.csproj#L1)).

  The license scan also finds the Microsoft Public License in Mono.Cecil, but only in the PDB
  reader, which is not in Mono.Cecil.dll
  ([Mono.Cecil.csproj, lines 9-16](https://github.com/jbevain/cecil/blob/5e52c3ab69a3ee1e9102edfea89177cf43a65535/Mono.Cecil.csproj#L9-L16)).

### Second build: release 2

Release 2 of the spec installs the DLLs with mode 644, requires `hicolor-icon-theme` (it owns the
icon folders), and adds Apache-2.0 and CC-BY-4.0 to the License tag
([spec changelog](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/bf1841e42f71911919b6098776ce58002d40a441/packaging/pinta/pinta.spec#L249-L256)). I tested it with mock first, with the same
result as in step 6 ([log, lines 303-310](results/pinta-rpm-mock-release-2.log#L303-L310)), and
rpmlint gives 0 errors ([rpmlint log, line 14](results/pinta-rpm-release-2-rpmlint.log#L14)).

[Build 11464036](https://copr.fedorainfracloud.org/coprs/nossiffe/pinta-from-source/build/11464036/) works on both Fedora versions. I keep its logs and
reviews here: [Fedora 45 log](results/pinta-copr-11464036-fedora-45.log.gz),
[Rawhide log](results/pinta-copr-11464036-rawhide.log.gz), and their main lines with line numbers
in [pinta-copr-summary.log](results/pinta-copr-summary.log).

| Check | Fedora 45 | Rawhide |
|---|---|---|
| Network | `'enable_net': False` ([summary, line 5](results/pinta-copr-summary.log#L5)) | same ([line 19](results/pinta-copr-summary.log#L19)) |
| Fedora's source-built packages | 10.0.115-1.fc45 and 11.0.100-1.fc45 ([lines 8-9](results/pinta-copr-summary.log#L8-L9)) | 10.0.115-2.fc46 and 11.0.100-1.fc46 ([lines 22-23](results/pinta-copr-summary.log#L22-L23)) |
| NuGet packages built | 25, none missing ([line 10](results/pinta-copr-summary.log#L10)) | same ([line 24](results/pinta-copr-summary.log#L24)) |
| Pinta's build | .NET SDK 10.0.115, net10.0 ([lines 11-12](results/pinta-copr-summary.log#L11-L12)) | same ([lines 25-26](results/pinta-copr-summary.log#L25-L26)) |
| `%check` | AppStream OK, `--version` gives 3.2 ([lines 13-14](results/pinta-copr-summary.log#L13-L14)) | same ([lines 27-28](results/pinta-copr-summary.log#L27-L28)) |
| Errors, mentions of nuget.org | none ([line 4](results/pinta-copr-summary.log#L4)) | none ([line 18](results/pinta-copr-summary.log#L18)) |
| rpmlint | 0 errors, 2 warnings ([review, lines 185-187](results/pinta-copr-11464036-fedora-45-review.txt#L185-L187)) | same ([review, lines 185-187](results/pinta-copr-11464036-rawhide-review.txt#L185-L187)) |
| Icon folders | owned ([review, lines 104-105](results/pinta-copr-11464036-fedora-45-review.txt#L104-L105)) | same |
| Sources | same SHA-256 as upstream for the 12 sources ([review, lines 212-249](results/pinta-copr-11464036-fedora-45-review.txt#L212-L249)) | same |

fedora-review ran on the RPMs built by Copr (`--prebuilt`,
[review, line 322](results/pinta-copr-11464036-fedora-45-review.txt#L322)). The only line marked
`[!]` asks the reviewer to test the build in mock
([review, line 132](results/pinta-copr-11464036-fedora-45-review.txt#L132)): step 6 does that.

The two rpmlint warnings:

- `specfile-warning sh: warning: setlocale`: the build machine has no en_US.UTF-8 locale.
- `only-non-binary-in-usr-lib`: the package is built for x86_64, but it has only .NET DLLs, no
  native binary. Step 8 makes it noarch.

fedora-review also lists two issues that do not apply here: a C or C++ compiler in BuildRequires
(Pinta is not C or C++), and the name `pinta`, which already exists in Fedora
([review, lines 27-38](results/pinta-copr-11464036-fedora-45-review.txt#L27-L38)): it is the old
package, last built for Fedora 40 ([packages.fedoraproject.org](https://packages.fedoraproject.org/pkgs/pinta/pinta/)).

### Limits

- The license review is not complete. Two questions are open: the GIR files used to generate
  GirCore's code are under LGPL-2.1 ([gir-files LICENSE](https://github.com/Gir-Core/gir-files/blob/520c994d143786b6c65e5bffdb6caa7ebcb1eac2/LICENSE)), and the Paint.NET
  exception of step 6.
- I did not install the RPMs from the Copr repository. The mock test of release 2 installs its own
  RPM with dnf ([log, lines 306-310](results/pinta-rpm-mock-release-2.log#L306-L310)).
- Only x86_64. Step 8 adds aarch64.

## Step 8: noarch (9 December 2026)

The RPM of steps 6 and 7 has no native code. By default, `dotnet publish` also makes a native
executable, the apphost
([UseAppHost](https://learn.microsoft.com/en-us/dotnet/core/project-sdk/msbuild-props#useapphost)),
but Pinta's install does not install it. It copies only the `.dll` and `.json` files of the publish
folder ([install.proj, lines 29-35](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/installer/linux/install.proj#L29-L35)),
and `/usr/bin/pinta` is a shell script that runs `dotnet .../Pinta.dll`
([pinta.in, line 5](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/installer/linux/pinta.in#L5)).

Release 3 of the spec keeps Pinta's install and makes the package noarch
([spec changelog](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/57b9f44fe18c6840053713e5f6b5264f4f24b017/packaging/pinta/pinta.spec#L255-L258)):

- `BuildArch: noarch` and `ExclusiveArch: %{dotnet_arches} noarch`
  ([spec, lines 74-77](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/57b9f44fe18c6840053713e5f6b5264f4f24b017/packaging/pinta/pinta.spec#L74-L77)), like
  the example of the Packaging Guidelines for a noarch package that needs an arched package
  ([Noarch with Unported Dependencies](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/index.adoc#L466-L497)).
  `%{dotnet_arches}` comes from redhat-rpm-config: aarch64, ppc64le, s390x and x86_64
  ([macros.dotnet-srpm, line 2](https://src.fedoraproject.org/rpms/redhat-rpm-config/blob/bf05e864876954830694324642d9eee7cef85ec1/f/macros.dotnet-srpm#_2), Fedora 45 branch).
- The files go into `/usr/lib/pinta`, not `/usr/lib64/pinta`
  ([spec, lines 28-29](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/57b9f44fe18c6840053713e5f6b5264f4f24b017/packaging/pinta/pinta.spec#L28-L29)
  and [lines 222-223](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/57b9f44fe18c6840053713e5f6b5264f4f24b017/packaging/pinta/pinta.spec#L222-L223)).
  rpmlint gives an error for a noarch package with files in `/usr/lib64`
  ([BinariesCheck.py, lines 218-224](https://github.com/rpm-software-management/rpmlint/blob/591256714fd1ff249343f4bdd8d4a63bd8456fc8/rpmlint/checks/BinariesCheck.py#L218-L224), rpmlint 2.9.0).
- gtk4 and libadwaita are required without `%{?_isa}`
  ([spec, lines 100-101](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/57b9f44fe18c6840053713e5f6b5264f4f24b017/packaging/pinta/pinta.spec#L100-L101)).

The Mono Packaging Guidelines say that Mono packages must not be noarch, because "the files may
differ due to strings referring to the build architecture"
([Mono.adoc, line 9](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/Mono.adoc#L9)).
Pinta runs on .NET, not on Mono, but I checked this point: see "Same files on x86_64 and on
aarch64" below.

### Build with mock

`test-pinta-rpm.sh` is the test of step 6. It now also runs rpmlint.

| Check | Result |
|---|---|
| mock build | OK, 5 minutes 39 seconds, a `noarch` RPM ([log, lines 301-308](results/pinta-rpm-mock-release-3.log#L301-L308)) |
| RPM installed with dnf in a new Fedora 45 container | `noarch`, 312 files, the launcher runs `/usr/lib/pinta/Pinta.dll`, `pinta --version` gives 3.2 ([log, lines 310-316](results/pinta-rpm-mock-release-3.log#L310-L316)) |
| rpmlint | 0 errors, 2 warnings ([log, lines 329-331](results/pinta-rpm-mock-release-3.log#L329-L331)) |

In this log, the `launcher:` line also shows `exec_prefix=/usr`
([line 314](results/pinta-rpm-mock-release-3.log#L314)): the test script searched for `^exec`. It
searches for `^exec ` now.

The two rpmlint warnings are the same as in step 7. `only-non-binary-in-usr-lib` stays with the
noarch package ([log, line 330](results/pinta-rpm-mock-release-3.log#L330)): rpmlint checks
`/usr/lib` like `/usr/lib64`
([BinariesCheck.py, line 25](https://github.com/rpm-software-management/rpmlint/blob/591256714fd1ff249343f4bdd8d4a63bd8456fc8/rpmlint/checks/BinariesCheck.py#L25)).

### Copr, on x86_64 and on aarch64

[Build 11464908](https://copr.fedorainfracloud.org/coprs/nossiffe/pinta-from-source/build/11464908/) builds release 3 in four chroots: Fedora 45 and Rawhide,
each on x86_64 and on aarch64. The four builds work. I keep their logs
([Fedora 45 x86_64](results/pinta-copr-11464908-fedora-45-x86_64.log.gz),
[Fedora 45 aarch64](results/pinta-copr-11464908-fedora-45-aarch64.log.gz),
[Rawhide x86_64](results/pinta-copr-11464908-fedora-rawhide-x86_64.log.gz),
[Rawhide aarch64](results/pinta-copr-11464908-fedora-rawhide-aarch64.log.gz)), their main lines
with line numbers in [pinta-copr-11464908-summary.log](results/pinta-copr-11464908-summary.log), and
their fedora-review reports.

| Check | Fedora 45 x86_64 | Fedora 45 aarch64 | Rawhide x86_64 | Rawhide aarch64 |
|---|---|---|---|---|
| Build platform | x86_64 ([summary, line 8](results/pinta-copr-11464908-summary.log#L8)) | aarch64 ([line 26](results/pinta-copr-11464908-summary.log#L26)) | x86_64 ([line 44](results/pinta-copr-11464908-summary.log#L44)) | aarch64 ([line 62](results/pinta-copr-11464908-summary.log#L62)) |
| Network | off ([line 5](results/pinta-copr-11464908-summary.log#L5)) | off ([line 23](results/pinta-copr-11464908-summary.log#L23)) | off ([line 41](results/pinta-copr-11464908-summary.log#L41)) | off ([line 59](results/pinta-copr-11464908-summary.log#L59)) |
| Fedora's source-built packages | 10.0.115-1.fc45, 11.0.100-1.fc45 ([lines 10-11](results/pinta-copr-11464908-summary.log#L10-L11)) | same ([lines 28-29](results/pinta-copr-11464908-summary.log#L28-L29)) | 10.0.115-2.fc46, 11.0.100-1.fc46 ([lines 46-47](results/pinta-copr-11464908-summary.log#L46-L47)) | same as Rawhide x86_64 ([lines 64-65](results/pinta-copr-11464908-summary.log#L64-L65)) |
| NuGet packages built | 25, none missing ([line 14](results/pinta-copr-11464908-summary.log#L14)) | same ([line 32](results/pinta-copr-11464908-summary.log#L32)) | same ([line 50](results/pinta-copr-11464908-summary.log#L50)) | same ([line 68](results/pinta-copr-11464908-summary.log#L68)) |
| `%check` | AppStream OK, `--version` gives 3.2 ([lines 17-18](results/pinta-copr-11464908-summary.log#L17-L18)) | same ([lines 35-36](results/pinta-copr-11464908-summary.log#L35-L36)) | same ([lines 53-54](results/pinta-copr-11464908-summary.log#L53-L54)) | same ([lines 71-72](results/pinta-copr-11464908-summary.log#L71-L72)) |
| RPM | `noarch` ([line 19](results/pinta-copr-11464908-summary.log#L19)) | `noarch` ([line 37](results/pinta-copr-11464908-summary.log#L37)) | `noarch` ([line 55](results/pinta-copr-11464908-summary.log#L55)) | `noarch` ([line 73](results/pinta-copr-11464908-summary.log#L73)) |
| Errors, mentions of nuget.org | none ([line 4](results/pinta-copr-11464908-summary.log#L4)) | none ([line 22](results/pinta-copr-11464908-summary.log#L22)) | none ([line 40](results/pinta-copr-11464908-summary.log#L40)) | none ([line 58](results/pinta-copr-11464908-summary.log#L58)) |
| rpmlint (fedora-review) | 0 errors, 2 warnings ([review, lines 170-172](results/pinta-copr-11464908-fedora-45-x86_64-review.txt#L170-L172)) | same ([review](results/pinta-copr-11464908-fedora-45-aarch64-review.txt#L170-L172)) | same ([review](results/pinta-copr-11464908-fedora-rawhide-x86_64-review.txt#L170-L172)) | same ([review](results/pinta-copr-11464908-fedora-rawhide-aarch64-review.txt#L170-L172)) |

As in step 7, the only line marked `[!]` in the reviews asks the reviewer to test the build in mock
([review, line 120](results/pinta-copr-11464908-fedora-45-x86_64-review.txt#L120)).

### Same files on x86_64 and on aarch64

[compare_noarch_rpms.py](scripts/compare_noarch_rpms.py) compares two RPMs file by file, with
SHA-256. I ran it on the RPMs of build 11464908
([pinta-copr-11464908-compare.txt](results/pinta-copr-11464908-compare.txt)).

- Fedora 45, x86_64 and aarch64: the two RPMs have the same 309 files. 308 are identical,
  including the 30 DLLs. Only `Pinta.deps.json` is different ([lines 8-12](results/pinta-copr-11464908-compare.txt#L8-L12)).
- In `Pinta.deps.json`, only the `sha512` values of 21 libraries are different: the 21 NuGet packages
  that the spec builds and that Pinta uses. The rest of the file is the same, including the value of
  System.CommandLine, which comes from Fedora ([lines 13-45](results/pinta-copr-11464908-compare.txt#L13-L45)).
- Rawhide, x86_64 and aarch64: same result ([lines 47-87](results/pinta-copr-11464908-compare.txt#L47-L87)).
- Fedora 45 x86_64 and Rawhide x86_64, two builds on x86_64: the same 21 values are different
  ([lines 89-129](results/pinta-copr-11464908-compare.txt#L89-L129)). So they also change between two
  builds on the same architecture.

### Limits

- I did not build on ppc64le and s390x (step 11 does).
- `/usr/lib/pinta` is my choice. I do not know yet if the SIG prefers another folder, for example
  `/usr/share/pinta`: the description of the rpmlint warning names `/usr/share`
  ([BinariesCheck.toml, lines 85-88](https://github.com/rpm-software-management/rpmlint/blob/591256714fd1ff249343f4bdd8d4a63bd8456fc8/rpmlint/descriptions/BinariesCheck.toml#L85-L88)).
- I did not test the user interface of release 3 by hand.
- I did not install the RPMs from the Copr repository.

## Step 9: the icons from Paint.NET, and the folder (10 December 2026)

### Icons from Paint.NET

[compare_png_images.py](scripts/compare_png_images.py) compares two folders of PNG images, pixel by
pixel. I ran it on all the PNG files of Pinta (commit 4152e12), with Paint.NET 3.36.7, Paint.NET 3.0
and the Silk icon set ([pinta-icons-compare.txt](results/pinta-icons-compare.txt), with the links to
these three sources).

- 34 of Pinta's 203 PNG files show the same image as a file of Paint.NET 3.36.7
  ([lines 7-42](results/pinta-icons-compare.txt#L7-L42)). One of them, `adjustments-curves.png`, is
  the unmodified `chart_curve.png` of Silk ([line 77](results/pinta-icons-compare.txt#L77)).
  Paint.NET's license says that these unmodified icons keep their own license
  ([License.txt, line 13](https://github.com/rivy/OpenPDN/blob/cca476b0df2a2f70996e6b9486ec45327631568c/src/Resources/Files/License.txt#L13)).
  That leaves 33 icons.
- The license of Paint.NET 3.36 puts its .PNG files under CC-BY-NC-ND-2.5 (exception 2, same
  line). Fedora does not allow this license
  ([CC-BY-NC-ND-2.5.toml, line 4](https://forge.fedoraproject.org/legal/fedora-license-data/src/commit/7d596349a19b469525b68f3522e8ff60d998af1b/data/CC-BY-NC-ND-2.5.toml#L4)).
- 27 of the 33 icons are also in Paint.NET 3.0
  ([lines 44-73](results/pinta-icons-compare.txt#L44-L73): 28 lines, with `adjustments-curves.png`).
  The license of Paint.NET 3.0 has only one exception, for "the Paint.NET logo and icon artwork"
  ([License.txt, lines 5-7](https://github.com/migueldeicaza/paint-mono/blob/88c2250cb278827d79cfd961cb3157700a258ead/src/Resources/Files/License.txt#L5-L7)).
  Pinta's readme says that its icons from Paint.NET 3.0 are used under the MIT license
  ([readme.md, lines 23-26](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/readme.md?plain=1#L23-L26)),
  and Pinta's copy of the license adds that Pinta does not use the Paint.NET logo or icon
  ([license-pdn.txt, line 20](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/license-pdn.txt#L20)).
  I do not know if Fedora reads this exception the same way.

Release 4 of the spec removes the 33 icons in `%prep`
([spec, lines 153-170](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/301869720778e36775610367a8f091411fdd2422/packaging/pinta/pinta.spec#L153-L170)).
`rm` has no `-f`: the build stops if one of these files is missing. Pinta's code uses three of them:
for the commands "Zoom to Selection", "Canvas Grid..." and "Rulers"
([ViewActions.cs, lines 89-93](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta.Core/Actions/ViewActions.cs#L89-L93),
[lines 121-125](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta.Core/Actions/ViewActions.cs#L121-L125),
[lines 139-143](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta.Core/Actions/ViewActions.cs#L139-L143)),
and for the window of the canvas grid settings
([CanvasGridSettingsDialog.cs, line 124](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta/Dialogs/CanvasGridSettingsDialog.cs#L124)).
The menus of Pinta 3 show no icons (see the captures below).

### Silk icons: CC-BY-2.5

5 PNG files are identical to Silk icons ([lines 75-81](results/pinta-icons-compare.txt#L75-L81)).
Silk's readme gives the Creative Commons Attribution 2.5 license
([readme.txt, lines 6-8](https://github.com/markjames/famfamfam-silk-icons/blob/ae40eb194a6e4e86ad64d677611868c3d22d3c2a/readme.txt#L6-L8)).
Pinta's readme says 3.0
([readme.md, lines 28-29](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/readme.md?plain=1#L28-L29)).
Release 4 adds CC-BY-2.5 to the License tag
([spec, lines 36-44](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/301869720778e36775610367a8f091411fdd2422/packaging/pinta/pinta.spec#L36-L44)).
Fedora allows it for content
([CC-BY-2.5.toml, line 4](https://forge.fedoraproject.org/legal/fedora-license-data/src/commit/7d596349a19b469525b68f3522e8ff60d998af1b/data/CC-BY-2.5.toml#L4)).

### Build with mock

`test-pinta-rpm.sh`, with release 4
([spec changelog](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/301869720778e36775610367a8f091411fdd2422/packaging/pinta/pinta.spec#L276-L279)):

| Check | Result |
|---|---|
| mock build | OK, 5 minutes 21 seconds, a `noarch` RPM ([log, lines 302-309](results/pinta-rpm-mock-release-4.log#L302-L309)) |
| RPM installed with dnf in a new Fedora 45 container | `noarch`, 279 files (312 in release 3, minus the 33 icons), `pinta --version` gives 3.2 ([log, lines 310-316](results/pinta-rpm-mock-release-4.log#L310-L316)) |
| rpmlint | 0 errors, the same 2 warnings as release 3 ([log, lines 329-331](results/pinta-rpm-mock-release-4.log#L329-L331)) |

### Copr

[Build 11469505](https://copr.fedorainfracloud.org/coprs/nossiffe/pinta-from-source/build/11469505/) builds release 4 in the four chroots of step 8. The four builds work
([Fedora 45 x86_64](results/pinta-copr-11469505-fedora-45-x86_64.log.gz),
[Fedora 45 aarch64](results/pinta-copr-11469505-fedora-45-aarch64.log.gz),
[Rawhide x86_64](results/pinta-copr-11469505-fedora-rawhide-x86_64.log.gz),
[Rawhide aarch64](results/pinta-copr-11469505-fedora-rawhide-aarch64.log.gz);
main lines in [pinta-copr-11469505-summary.log](results/pinta-copr-11469505-summary.log)):

| Check | Fedora 45 x86_64 | Fedora 45 aarch64 | Rawhide x86_64 | Rawhide aarch64 |
|---|---|---|---|---|
| Network | off ([summary, line 5](results/pinta-copr-11469505-summary.log#L5)) | off ([line 23](results/pinta-copr-11469505-summary.log#L23)) | off ([line 41](results/pinta-copr-11469505-summary.log#L41)) | off ([line 59](results/pinta-copr-11469505-summary.log#L59)) |
| Build platform | x86_64 ([line 8](results/pinta-copr-11469505-summary.log#L8)) | aarch64 ([line 26](results/pinta-copr-11469505-summary.log#L26)) | x86_64 ([line 44](results/pinta-copr-11469505-summary.log#L44)) | aarch64 ([line 62](results/pinta-copr-11469505-summary.log#L62)) |
| NuGet packages built | 25, none missing ([line 14](results/pinta-copr-11469505-summary.log#L14)) | same ([line 32](results/pinta-copr-11469505-summary.log#L32)) | same ([line 50](results/pinta-copr-11469505-summary.log#L50)) | same ([line 68](results/pinta-copr-11469505-summary.log#L68)) |
| `%check` | AppStream OK, `--version` gives 3.2 ([lines 17-18](results/pinta-copr-11469505-summary.log#L17-L18)) | same ([lines 35-36](results/pinta-copr-11469505-summary.log#L35-L36)) | same ([lines 53-54](results/pinta-copr-11469505-summary.log#L53-L54)) | same ([lines 71-72](results/pinta-copr-11469505-summary.log#L71-L72)) |
| RPM | `noarch` ([line 19](results/pinta-copr-11469505-summary.log#L19)) | `noarch` ([line 37](results/pinta-copr-11469505-summary.log#L37)) | `noarch` ([line 55](results/pinta-copr-11469505-summary.log#L55)) | `noarch` ([line 73](results/pinta-copr-11469505-summary.log#L73)) |
| Errors, mentions of nuget.org | none ([line 4](results/pinta-copr-11469505-summary.log#L4)) | none ([line 22](results/pinta-copr-11469505-summary.log#L22)) | none ([line 40](results/pinta-copr-11469505-summary.log#L40)) | none ([line 58](results/pinta-copr-11469505-summary.log#L58)) |
| rpmlint (fedora-review) | 0 errors, 2 warnings ([review, line 172](results/pinta-copr-11469505-fedora-45-x86_64-review.txt#L172)) | same ([review](results/pinta-copr-11469505-fedora-45-aarch64-review.txt#L172)) | same ([review](results/pinta-copr-11469505-fedora-rawhide-x86_64-review.txt#L172)) | same ([review](results/pinta-copr-11469505-fedora-rawhide-aarch64-review.txt#L172)) |

The comparison of step 8 gives the same result with 276 files instead of 309: only `Pinta.deps.json`
is different, and only the `sha512` values of the same 21 libraries
([pinta-copr-11469505-compare.txt, lines 5-45](results/pinta-copr-11469505-compare.txt#L5-L45),
[lines 47-87](results/pinta-copr-11469505-compare.txt#L47-L87),
[lines 89-129](results/pinta-copr-11469505-compare.txt#L89-L129)).

### Which folder: `/usr/lib/pinta` or `/usr/share/pinta`

The rpmlint warning `only-non-binary-in-usr-lib` names `/usr/share` (step 8, limits). But Pinta
finds its translations from its own folder. On Linux, if the parent folder of Pinta's folder is
named `lib`, Pinta uses `$prefix/share`. Otherwise, it uses its own folder
([SystemManager.cs, lines 81-113](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta.Core/Managers/SystemManager.cs#L81-L113)).
It looks for the translations in the `locale` folder inside
([Main.cs, line 49](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta/Main.cs#L49)).
The RPM installs them in `/usr/share/locale`.

`test-pinta-gui.sh` can now start Pinta from three folders, with a language
([script, lines 23-28](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/a370fc37b01088ed4fe2c8096630038f9fd788c5/scripts/test-pinta-gui.sh#L23-L28)).
The image has the RPM, the French language pack, and two copies of `/usr/lib/pinta`:
`/usr/share/pinta` and `/usr/lib64/pinta`
([lines 92-100](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/a370fc37b01088ed4fe2c8096630038f9fd788c5/scripts/test-pinta-gui.sh#L92-L100)).
In Fedora's container image, `%_install_langs` is `en_US`
([log, line 2](results/pinta-translations-cli.log#L2)). The scripts now remove this setting before
dnf installs the RPM, and check that the French `pinta.mo` is there
([log, line 3](results/pinta-translations-cli.log#L3)).

With `LANG=fr_FR.UTF-8`, I opened the "Adjustments" menu in each folder:

| Pinta's folder | Pinta's text | Capture |
|---|---|---|
| `/usr/lib/pinta` (the RPM) | French | [pinta-fr-usr-lib-pinta.png](results/pinta-fr-usr-lib-pinta.png) |
| `/usr/share/pinta` | English | [pinta-fr-usr-share-pinta.png](results/pinta-fr-usr-share-pinta.png) |
| `/usr/lib64/pinta` | English | [pinta-fr-usr-lib64-pinta.png](results/pinta-fr-usr-lib64-pinta.png) |

In the three captures, the keyboard shortcuts are French ("Maj+Ctrl"), also in the two captures where
Pinta's text is English. A warning in the log is partly French in the three runs
([line 41](results/pinta-rpm-gui-folders.log#L41), [line 85](results/pinta-rpm-gui-folders.log#L85),
[line 129](results/pinta-rpm-gui-folders.log#L129)). So the language is French in the three runs, and
only Pinta's own text changes.
The last two captures are the same image, pixel for pixel. Before each run, the script shows Pinta's
folder, and that `Pinta.dll` and the French `pinta.mo` are in the image
([log, lines 32-35](results/pinta-rpm-gui-folders.log#L32-L35),
[lines 76-79](results/pinta-rpm-gui-folders.log#L76-L79),
[lines 120-123](results/pinta-rpm-gui-folders.log#L120-L123)). Pinta closed with exit code 0 each
time ([line 44](results/pinta-rpm-gui-folders.log#L44), [line 88](results/pinta-rpm-gui-folders.log#L88),
[line 132](results/pinta-rpm-gui-folders.log#L132)).

So with `/usr/share/pinta`, Pinta's own text stays in English. I keep `/usr/lib/pinta`, and the
rpmlint warning. `/usr/share/pinta` would need a change in Pinta's code, or a patch in the spec.

`test-pinta-translations.sh` checks the same thing with `--help`, without the user interface.
The help text is English in the three folders, even in `/usr/lib/pinta`
([log, lines 4-31](results/pinta-translations-cli.log#L4-L31)), so this test does not answer.

### Test of Pinta pull request 2417

After my mail, Tom Deseyn opened
[Pinta pull request 2417](https://github.com/PintaProject/Pinta/pull/2417). With its commit, Pinta
also uses `$prefix/share` when its folder is in `lib64`, and uses the `share` folder itself when
its folder is in `share`
([commit bb4f08e](https://github.com/PintaProject/Pinta/pull/2417/commits/bb4f08e10d200b52783eea8cc8bd4143f092d2e8)).

Release 5 of the spec, only on the branch `test-pr-2417`, adds this commit as a patch
([spec, lines 75-78](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0a85df3ce4d25c02cd0fc12f1d5939fee4016dd0/packaging/pinta/pinta.spec#L75-L78),
[line 193](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/0a85df3ce4d25c02cd0fc12f1d5939fee4016dd0/packaging/pinta/pinta.spec#L193)).
It still installs Pinta in `/usr/lib/pinta`. I ran the same tests:

| Check | Result |
|---|---|
| mock build and RPM | OK, `noarch`, 279 files, `pinta --version` gives 3.2 ([log, lines 301-315](results/pinta-pr-2417-rpm-mock.log#L301-L315)) |
| rpmlint | 0 errors, the same 2 warnings ([log, line 330](results/pinta-pr-2417-rpm-mock.log#L330)) |
| Pinta's text from `/usr/lib/pinta` | French ([capture](results/pinta-pr-2417-fr-usr-lib-pinta.png), [log, lines 1102-1105](results/pinta-pr-2417-gui-usr-lib.log#L1102-L1105)) |
| Pinta's text from `/usr/share/pinta` | French ([capture](results/pinta-pr-2417-fr-usr-share-pinta.png), [log, lines 53-56](results/pinta-pr-2417-gui-usr-share.log#L53-L56)) |
| Pinta's text from `/usr/lib64/pinta` | French ([capture](results/pinta-pr-2417-fr-usr-lib64-pinta.png), [log, lines 52-55](results/pinta-pr-2417-gui-usr-lib64.log#L52-L55)) |

The three captures are the same image, pixel for pixel. Pinta closed with exit code 0 each time
([line 1114](results/pinta-pr-2417-gui-usr-lib.log#L1114),
[line 65](results/pinta-pr-2417-gui-usr-share.log#L65),
[line 64](results/pinta-pr-2417-gui-usr-lib64.log#L64)).

So with this pull request, Pinta's files could go into `/usr/share/pinta`. The spec on `main` keeps
`/usr/lib/pinta` until the pull request is merged.

### Limits

- I tested one language, French, by hand, once in each folder (and once more with the pull
  request).
- Pinta also adds `icons` in the same folder to the icon theme's search path
  ([Main.cs, line 108](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta/Main.cs#L108)).
  I did not test the icons from `/usr/share/pinta` (step 11 does).
- I did not compare Pinta's icons with the Visual Studio 2005 Image Library, which Paint.NET's
  license also names (exception 2).
- I keep CC-BY-3.0 in the License tag, for the Fugue icons named in Pinta's readme (step 10
  removes it).
- I did not install the RPMs from the Copr repository.

## Step 10: the license review (11 December 2026)

I followed Fedora's legal documentation and packaging guidelines:

- The License tag lists the licenses of the source code, but not the licenses of material that is
  not copied into the binary RPM, verbatim or transformed (for example, by compilation)
  ([license-field.adoc, lines 82-88](https://gitlab.com/fedora/legal/fedora-legal-docs/-/blob/89ae3042b212df100788c7d675939042f26a218d/modules/ROOT/pages/license-field.adoc#L82-88)).
- Any license of anything in the source code must be allowed in Fedora, even if it is not in the
  License tag ([lines 52-57](https://gitlab.com/fedora/legal/fedora-legal-docs/-/blob/89ae3042b212df100788c7d675939042f26a218d/modules/ROOT/pages/license-field.adoc#L52-57)).
- A license that a project names, but that no longer applies to anything in it (a "phantom
  license"), is not in the License tag
  ([identify.adoc, lines 43-63](https://gitlab.com/fedora/legal/fedora-legal-docs/-/blob/89ae3042b212df100788c7d675939042f26a218d/modules/ROOT/pages/identify.adoc#L43-63)).
- If upstream does not ship the text of a license, the packager asks upstream to add it. If
  upstream does not do it, the packager includes a copy of it in `%license`
  ([LicensingGuidelines.adoc, lines 52-80](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/LicensingGuidelines.adoc#L52-L80)).

### Tools

- licensecheck, from fedora-review in Copr build 11469505 (release 4), on all the sources after
  `%prep` ([pinta-copr-11469505-licensecheck.txt](results/pinta-copr-11469505-licensecheck.txt)).
- ScanCode 33.0.0, on the sources that end in the RPM
  ([pinta-license-scancode.txt](results/pinta-license-scancode.txt)). It names no license for 170
  files: 95 Pinta files with the Paint.NET notice "See license-pdn.txt", and 75 translations, which
  say that they use Pinta's license.
- By hand: the DLLs of the release 4 RPM, Pinta's git history and the metadata of the icons.

### What changes in release 6

| Finding | Proof | Change |
|---|---|---|
| The 33 icons from Paint.NET (CC-BY-NC-ND-2.5, not allowed) were still in the source RPM, in Pinta's archive | Step 9, and the rule of lines 52-57 above | `Source0` is Pinta's archive without these icons, made by [pinta-generate-tarball.sh](packaging/pinta/pinta-generate-tarball.sh), like the example for prohibited code in [SourceURL.adoc, lines 106-136](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/SourceURL.adoc#L106-L136). `%prep` stops if one of them is there |
| No Fugue icon is left in Pinta. The closest Fugue icon is 37.1% different | [pinta-icons-fugue.txt, lines 7-13](results/pinta-icons-fugue.txt#L7-L13). Pinta 1.0 had a probable Fugue icon (6.6% different, [line 17](results/pinta-icons-fugue.txt#L17)). Script: [closest_png_images.py](scripts/closest_png_images.py) | CC-BY-3.0 is a phantom license: removed from the License tag |
| The SVG file of the application icon gives its license: CC BY-SA 2.0, by Jakub Steiner, from Tango | [com.github.PintaProject.Pinta.svg, lines 237-262](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta.Resources/icons/hicolor/scalable/apps/com.github.PintaProject.Pinta.svg?plain=1#L237-L262) | CC-BY-SA-2.0 added ([allowed-content](https://forge.fedoraproject.org/legal/fedora-license-data/src/commit/7d596349a19b469525b68f3522e8ff60d998af1b/data/CC-BY-SA-2.0.toml)) |
| The AppStream metadata is under CC0-1.0 | [metainfo.xml.in, line 8](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/xdg/com.github.PintaProject.Pinta.metainfo.xml.in?plain=1#L8), and Fedora's own example with an appdata file under CC0-1.0 ([license-field.adoc, lines 104-115](https://gitlab.com/fedora/legal/fedora-legal-docs/-/blob/89ae3042b212df100788c7d675939042f26a218d/modules/ROOT/pages/license-field.adoc#L104-115)) | CC0-1.0 added |
| Apache-2.0 applies to `WebRequestHelper.cs`, which is in `Mono.Addins.Setup.dll`, and to the Material icons, like `edit-selection-offset.png`. None of them ships the text of Apache-2.0 | [WebRequestHelper.cs, lines 8-17](https://github.com/mono/mono-addins/blob/837c3290113fde43d7bc2a9b390d533bb3a5fbed/Mono.Addins.Setup/Mono.Addins.Setup/WebRequestHelper.cs#L8-L17), [readme.md of the SVG icons, lines 11-14](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta.Resources/icons/hicolor/scalable/readme.md?plain=1#L11-L14), [commit 434e4eb](https://github.com/PintaProject/Pinta/commit/434e4eb6c7b0041d84901ef16d25357c4f2ab9b4) | Apache-2.0 stays. Its text (Serilog's `LICENSE` file) goes into `%license` |
| System.CommandLine comes from Fedora's .NET source-built packages, and its NuGet package has no license file | [System.CommandLine-LICENSE.md](packaging/pinta/System.CommandLine-LICENSE.md), from [LICENSE.md of command-line-api](https://github.com/dotnet/command-line-api/blob/64c271e7aef814426eb4953cbc849befa8dfed4f/LICENSE.md), unchanged since 2019 | The file goes into `%license` |

### What stays

- **The GIR files (LGPL-2.1)** are only used during the build: GirCore generates its C# code from
  them. The documentation of the GIR files is not in the DLLs: of about 36,000 documentation
  phrases, none is in the 14 DLLs
  ([pinta-license-gir-docs.txt](results/pinta-license-gir-docs.txt), made with
  [find_gir_docs_in_dll.py](scripts/find_gir_docs_in_dll.py)). So LGPL-2.1 is not in the License
  tag. This is my reading of the rule of lines 82-88: the DLLs have the names and signatures of
  the GObject libraries.
- **Only in the source RPM, all allowed in Fedora**: Microsoft Public License (the PDB code of
  Cecil, not built,
  [licensecheck, line 997](results/pinta-copr-11469505-licensecheck.txt#L997)), GNU Free
  Documentation License (SharpZipLib's documentation,
  [line 190](results/pinta-copr-11469505-licensecheck.txt#L190)), CC-BY-SA-3.0 (the logo of
  GirCore, [line 16](results/pinta-copr-11469505-licensecheck.txt#L16)), Serilog and OneOf (only
  used during the build).
- **The other icons**: Pinta contributors (Pinta's license, MIT) and Silk (CC-BY-2.5, see step 9;
  Pinta's readme says 3.0), named in
  [Pinta's readme, lines 23-35](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/readme.md?plain=1#L23-L35);
  Fluent (MIT) and GIMP (CC-BY-4.0), named in
  [readme.md of the SVG icons, lines 16-24](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta.Resources/icons/hicolor/scalable/readme.md?plain=1#L16-L24).

The License tag of release 6
([spec, lines 36-50](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/411dcc1bbecc4685aaf4b1ff7fcb941b22664acb/packaging/pinta/pinta.spec#L36-L50)):

`MIT AND Apache-2.0 AND BSL-1.0 AND CC-BY-2.5 AND CC-BY-4.0 AND CC-BY-SA-2.0 AND CC0-1.0`

### Checks

- `pinta-generate-tarball.sh` removes exactly the 33 icons. Made on my computer and in the
  workspace of the AI assistant, the clean archive is the same file (SHA-256 `3639d46f…`), from
  two copies of Pinta's archive that are not the same file: `8fe5cb4a…` on my computer
  ([log, lines 37-41](results/pinta-rpm-mock-release-6.log#L37-L41)), `a11b5bb0…` in the
  workspace.
- `%prep` stops with Pinta's archive, which has the icons, and works with the clean archive.
- No PNG file of the source RPM is a Paint.NET image, except the Silk icon of step 9
  ([pinta-srpm-6-paintdotnet.txt](results/pinta-srpm-6-paintdotnet.txt)).
- The source RPM has the clean archive, not Pinta's archive, and the same spec and scripts as
  this repository ([pinta-srpm-release-6-files.txt](results/pinta-srpm-release-6-files.txt)).

| Check | Result |
|---|---|
| mock build | OK, 6 minutes 20 seconds, a `noarch` RPM ([log, lines 307-314](results/pinta-rpm-mock-release-6.log#L307-L314)) |
| RPM installed with dnf in a new Fedora 45 container | `noarch`, 281 files (279 in release 4, plus the texts of Apache-2.0 and of System.CommandLine's license), `pinta --version` gives 3.2 ([log, lines 315-321](results/pinta-rpm-mock-release-6.log#L315-L321)) |
| rpmlint | 0 errors, 3 warnings ([log, lines 334-337](results/pinta-rpm-mock-release-6.log#L334-L337)). The new warning is `invalid-url Source0`: `Source0` is a file made by a script, not a URL, like `libfoo-1.0-nopatents.tar.gz` in the example of [SourceURL.adoc, lines 112-121](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/SourceURL.adoc#L112-L121) |
| License files in the RPM | 10: the 8 of release 4, `Apache-2.0.txt` and `System.CommandLine-LICENSE.md` ([list](results/pinta-rpm-release-6-license-files.txt), from the first build of release 6, with the same spec and the same clean archive) |

### Release 6 in Copr

[Build 11475639](https://copr.fedorainfracloud.org/coprs/nossiffe/pinta-from-source/build/11475639/)
builds this source RPM (SHA-256 `7f8ffe89…`) in the four chroots of step 8. The four builds work
([Fedora 45 x86_64](results/pinta-copr-11475639-fedora-45-x86_64.log.gz),
[Fedora 45 aarch64](results/pinta-copr-11475639-fedora-45-aarch64.log.gz),
[Rawhide x86_64](results/pinta-copr-11475639-fedora-rawhide-x86_64.log.gz),
[Rawhide aarch64](results/pinta-copr-11475639-fedora-rawhide-aarch64.log.gz);
main lines in [pinta-copr-11475639-summary.log](results/pinta-copr-11475639-summary.log)):

| Check | Fedora 45 x86_64 | Fedora 45 aarch64 | Rawhide x86_64 | Rawhide aarch64 |
|---|---|---|---|---|
| Network | off ([summary, line 5](results/pinta-copr-11475639-summary.log#L5)) | off ([line 23](results/pinta-copr-11475639-summary.log#L23)) | off ([line 41](results/pinta-copr-11475639-summary.log#L41)) | off ([line 59](results/pinta-copr-11475639-summary.log#L59)) |
| Build platform | x86_64 ([line 8](results/pinta-copr-11475639-summary.log#L8)) | aarch64 ([line 26](results/pinta-copr-11475639-summary.log#L26)) | x86_64 ([line 44](results/pinta-copr-11475639-summary.log#L44)) | aarch64 ([line 62](results/pinta-copr-11475639-summary.log#L62)) |
| NuGet packages built | 25, none missing ([line 14](results/pinta-copr-11475639-summary.log#L14)) | same ([line 32](results/pinta-copr-11475639-summary.log#L32)) | same ([line 50](results/pinta-copr-11475639-summary.log#L50)) | same ([line 68](results/pinta-copr-11475639-summary.log#L68)) |
| `%check` | AppStream OK, `--version` gives 3.2 ([lines 17-18](results/pinta-copr-11475639-summary.log#L17-L18)) | same ([lines 35-36](results/pinta-copr-11475639-summary.log#L35-L36)) | same ([lines 53-54](results/pinta-copr-11475639-summary.log#L53-L54)) | same ([lines 71-72](results/pinta-copr-11475639-summary.log#L71-L72)) |
| RPM | `noarch` ([line 19](results/pinta-copr-11475639-summary.log#L19)) | `noarch` ([line 37](results/pinta-copr-11475639-summary.log#L37)) | `noarch` ([line 55](results/pinta-copr-11475639-summary.log#L55)) | `noarch` ([line 73](results/pinta-copr-11475639-summary.log#L73)) |
| Errors, mentions of nuget.org | none ([line 4](results/pinta-copr-11475639-summary.log#L4)) | none ([line 22](results/pinta-copr-11475639-summary.log#L22)) | none ([line 40](results/pinta-copr-11475639-summary.log#L40)) | none ([line 58](results/pinta-copr-11475639-summary.log#L58)) |
| rpmlint (fedora-review) | 0 errors, the 3 warnings of my build ([review, lines 172-175](results/pinta-copr-11475639-fedora-45-x86_64-review.txt#L172-L175)) | same ([review](results/pinta-copr-11475639-fedora-45-aarch64-review.txt#L172-L175)) | same ([review](results/pinta-copr-11475639-fedora-rawhide-x86_64-review.txt#L172-L175)) | same ([review](results/pinta-copr-11475639-fedora-rawhide-aarch64-review.txt#L172-L175)) |

- The four RPMs have 281 files, the 10 license files and the License tag of the spec
  ([pinta-copr-11475639-license-files.txt](results/pinta-copr-11475639-license-files.txt)).
- The comparison of step 8 gives the same result as release 4, with 278 files instead of 276
  ([pinta-copr-11475639-compare.txt](results/pinta-copr-11475639-compare.txt)).
- licensecheck gives the same result as release 4, plus the two new license files
  ([pinta-copr-11475639-licensecheck-diff.txt](results/pinta-copr-11475639-licensecheck-diff.txt)).
  It still names CC-BY-NC-ND-2.5 for `license-pdn.txt`
  ([release 4, lines 186-188](results/pinta-copr-11469505-licensecheck.txt#L186-L188)): this file
  is the text of Paint.NET's license, for the Paint.NET 3.36 code (MIT). The 33 icons from
  Paint.NET are not in the sources any more.
- fedora-review adds one item to check by hand: "SourceX tarball generation or download is
  documented" ([review, lines 129-130](results/pinta-copr-11475639-fedora-45-x86_64-review.txt#L129-L130)).
  The comment above `Source0` documents it
  ([spec, lines 53-57](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/411dcc1bbecc4685aaf4b1ff7fcb941b22664acb/packaging/pinta/pinta.spec#L53-L57)).

## Step 11: Pinta in `/usr/share/pinta` (12 December 2026)

Pinta pull request 2417 is merged, as
[commit 3801ccc8](https://github.com/PintaProject/Pinta/commit/3801ccc8d0bc4413cb5e7db3676be63d853ab292):
the same change as the commit that I tested in step 9. Pinta's changelog names it
([CHANGELOG.md, line 102](https://github.com/PintaProject/Pinta/blob/3db2e269b8a19bb184c8d66e56037a51c3698f17/CHANGELOG.md?plain=1#L102)).

### What changes in the spec

| Change | Why |
|---|---|
| Pinta commit 3db2e26 (12 December 2026), the last commit of `master` ([spec, lines 6-14](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/16c21963c5f5f67e0a5b44aefe4d4e9ff0aa5c1c/packaging/pinta/pinta.spec#L6-L14)) | It has commit 3801ccc8. Since 4152e12, 8 commits change 7 files and add no file ([compare](https://github.com/PintaProject/Pinta/compare/4152e12c0e30be98db5ee2b21e188abde29ad650...3db2e269b8a19bb184c8d66e56037a51c3698f17)). |
| Pinta's files in `/usr/share/pinta`, with `--libdir=%{_datadir}` ([spec, lines 33-34](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/16c21963c5f5f67e0a5b44aefe4d4e9ff0aa5c1c/packaging/pinta/pinta.spec#L33-L34) and [lines 258-260](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/16c21963c5f5f67e0a5b44aefe4d4e9ff0aa5c1c/packaging/pinta/pinta.spec#L258-L260)) | From `/usr/share/pinta`, Pinta now uses `/usr/share` for its translations and icons ([SystemManager.cs, lines 84-97](https://github.com/PintaProject/Pinta/blob/3db2e269b8a19bb184c8d66e56037a51c3698f17/Pinta.Core/Managers/SystemManager.cs#L84-L97), [Main.cs, lines 49 and 108](https://github.com/PintaProject/Pinta/blob/3db2e269b8a19bb184c8d66e56037a51c3698f17/Pinta/Main.cs#L49-L108)). The rpmlint warning `only-non-binary-in-usr-lib` names `/usr/share` (step 8). |
| `Version: 3.1.2^20261212.3db2e26` and `Release: 1` ([spec, lines 37-38](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/16c21963c5f5f67e0a5b44aefe4d4e9ff0aa5c1c/packaging/pinta/pinta.spec#L37-L38)) | Fedora's rule for a snapshot: the last release, `^`, a number (here the date of the commit), `.`, the short commit ([Versioning.adoc, lines 148-167](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/Versioning.adoc#L148-L167)). The last release of Pinta is 3.1.2 ([CHANGELOG.md, line 105](https://github.com/PintaProject/Pinta/blob/3db2e269b8a19bb184c8d66e56037a51c3698f17/CHANGELOG.md?plain=1#L105)). The old version, `3.2~20261201git4152e12`, did not follow this rule. |

For RPM, the old version `3.2~20261201git4152e12` is newer than `3.1.2^20261212.3db2e26`. So in my
Copr project, dnf does not update release 6 to this package. The `3.2~` versions are only in my
Copr project, so I do not add an `Epoch`: the guidelines say to add one only when it is needed
([Versioning.adoc, lines 57-64](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/Versioning.adoc#L57-L64)).

The test scripts now find the folder where the RPM puts Pinta, from the launcher
([test-pinta-gui.sh](scripts/test-pinta-gui.sh), [test-pinta-translations.sh](scripts/test-pinta-translations.sh)).

### Checks

| Check | Result |
|---|---|
| Clean archive | `pinta-generate-tarball.sh` removes the 33 icons from this commit too ([log, lines 37-41](results/pinta-3db2e26-rpm-mock.log#L37-L41)) |
| Source RPM | The clean archive, not Pinta's archive, and the same spec and scripts as this repository ([pinta-srpm-3db2e26-files.txt](results/pinta-srpm-3db2e26-files.txt)) |
| mock build | OK, 7 minutes, a `noarch` RPM ([log, lines 307-314](results/pinta-3db2e26-rpm-mock.log#L307-L314)) |
| RPM installed with dnf in a new Fedora 45 container | 281 files, launcher `exec dotnet /usr/share/pinta/Pinta.dll`, `pinta --version` gives 3.2 ([log, lines 315-321](results/pinta-3db2e26-rpm-mock.log#L315-L321)) |
| rpmlint | 0 errors, 2 warnings: `only-non-binary-in-usr-lib` is gone ([log, lines 334-337](results/pinta-3db2e26-rpm-mock.log#L334-L337)) |
| User interface, `LANG=fr_FR.UTF-8` | Started with `pinta`, from `/usr/share/pinta` ([log, lines 1102-1107](results/pinta-3db2e26-gui-usr-share.log#L1102-L1107)): French menus, and the icons of the tools ([capture](results/pinta-3db2e26-fr-usr-share-pinta.png), [View menu](results/pinta-3db2e26-fr-view-menu.png)). Pinta exited with code 0 ([line 1115](results/pinta-3db2e26-gui-usr-share.log#L1115)). |

### In Copr

[Build 11478982](https://copr.fedorainfracloud.org/coprs/nossiffe/pinta-from-source/build/11478982/)
builds this source RPM (SHA-256 `32ae8f3e…`) in the four chroots of step 8. The four builds work
([Fedora 45 x86_64](results/pinta-copr-11478982-fedora-45-x86_64.log.gz),
[Fedora 45 aarch64](results/pinta-copr-11478982-fedora-45-aarch64.log.gz),
[Rawhide x86_64](results/pinta-copr-11478982-fedora-rawhide-x86_64.log.gz),
[Rawhide aarch64](results/pinta-copr-11478982-fedora-rawhide-aarch64.log.gz);
main lines in [pinta-copr-11478982-summary.log](results/pinta-copr-11478982-summary.log)):

| Check | Fedora 45 x86_64 | Fedora 45 aarch64 | Rawhide x86_64 | Rawhide aarch64 |
|---|---|---|---|---|
| Network | off ([summary, line 5](results/pinta-copr-11478982-summary.log#L5)) | off ([line 23](results/pinta-copr-11478982-summary.log#L23)) | off ([line 41](results/pinta-copr-11478982-summary.log#L41)) | off ([line 59](results/pinta-copr-11478982-summary.log#L59)) |
| Build platform | x86_64 ([line 8](results/pinta-copr-11478982-summary.log#L8)) | aarch64 ([line 26](results/pinta-copr-11478982-summary.log#L26)) | x86_64 ([line 44](results/pinta-copr-11478982-summary.log#L44)) | aarch64 ([line 62](results/pinta-copr-11478982-summary.log#L62)) |
| NuGet packages built | 25, none missing ([line 14](results/pinta-copr-11478982-summary.log#L14)) | same ([line 32](results/pinta-copr-11478982-summary.log#L32)) | same ([line 50](results/pinta-copr-11478982-summary.log#L50)) | same ([line 68](results/pinta-copr-11478982-summary.log#L68)) |
| `%check` | AppStream OK, `--version` gives 3.2 ([lines 17-18](results/pinta-copr-11478982-summary.log#L17-L18)) | same ([lines 35-36](results/pinta-copr-11478982-summary.log#L35-L36)) | same ([lines 53-54](results/pinta-copr-11478982-summary.log#L53-L54)) | same ([lines 71-72](results/pinta-copr-11478982-summary.log#L71-L72)) |
| RPM | `noarch` ([line 19](results/pinta-copr-11478982-summary.log#L19)) | `noarch` ([line 37](results/pinta-copr-11478982-summary.log#L37)) | `noarch` ([line 55](results/pinta-copr-11478982-summary.log#L55)) | `noarch` ([line 73](results/pinta-copr-11478982-summary.log#L73)) |
| Errors, mentions of nuget.org | none ([line 4](results/pinta-copr-11478982-summary.log#L4)) | none ([line 22](results/pinta-copr-11478982-summary.log#L22)) | none ([line 40](results/pinta-copr-11478982-summary.log#L40)) | none ([line 58](results/pinta-copr-11478982-summary.log#L58)) |
| rpmlint (fedora-review) | 0 errors, the 2 warnings of my build ([review, lines 172-174](results/pinta-copr-11478982-fedora-45-x86_64-review.txt#L172-L174)) | same ([review](results/pinta-copr-11478982-fedora-45-aarch64-review.txt#L172-L174)) | same ([review](results/pinta-copr-11478982-fedora-rawhide-x86_64-review.txt#L172-L174)) | same ([review](results/pinta-copr-11478982-fedora-rawhide-aarch64-review.txt#L172-L174)) |

- The four RPMs have 281 files, the 10 license files and the License tag of release 6
  ([pinta-copr-11478982-license-files.txt](results/pinta-copr-11478982-license-files.txt)). The files are the files of
  release 6, in `/usr/share/pinta` instead of `/usr/lib/pinta`.
- The comparison of step 8 gives the same kind of result: only `Pinta.deps.json` is different, and
  only by the `sha512` values of some rebuilt NuGet packages (20, 20 and 19 of them; 21 in releases 4 and 6)
  ([pinta-copr-11478982-compare.txt](results/pinta-copr-11478982-compare.txt)).
- licensecheck gives the same result as release 6, except the names of the build folders
  ([pinta-copr-11478982-licensecheck-diff.txt](results/pinta-copr-11478982-licensecheck-diff.txt)).

### Release 2: the checklist of fedora-review

I answered the items of fedora-review's checklist that a reviewer checks by hand
([pinta-review-checklist.md](results/pinta-review-checklist.md)). I found one problem: after
`%prep`, the build folder had prebuilt binaries, in Mono.Cecil's test folders, which the Packaging
Guidelines do not allow. Release 2 of the spec removes them, and stops if one is left. It also adds
comments: the upstream status of each patch, why Pinta is a snapshot, and why `%check` does not run
Pinta's unit tests.

| Check | Result |
|---|---|
| Source RPM | The same clean archive, and the same spec and scripts as this repository ([pinta-srpm-3db2e26-2-files.txt](results/pinta-srpm-3db2e26-2-files.txt)) |
| mock build | OK, 7 minutes 30 seconds, a `noarch` RPM ([log, lines 307-314](results/pinta-3db2e26-2-rpm-mock.log#L307-L314)) |
| RPM installed with dnf in a new Fedora 45 container | 281 files, launcher `exec dotnet /usr/share/pinta/Pinta.dll`, `pinta --version` gives 3.2 ([log, lines 315-321](results/pinta-3db2e26-2-rpm-mock.log#L315-L321)) |
| rpmlint | 0 errors, the same 2 warnings ([log, lines 334-337](results/pinta-3db2e26-2-rpm-mock.log#L334-L337)) |

#### Release 2 in Copr, on four architectures

[Build 11479367](https://copr.fedorainfracloud.org/coprs/nossiffe/pinta-from-source/build/11479367/)
builds this source RPM (SHA-256 `4685f9ae…`) for Fedora 45 and Rawhide, on x86_64 and aarch64 like
before, and now also on ppc64le and s390x, the two other architectures of `%{dotnet_arches}`. The
eight builds work (main lines in [pinta-copr-11479367-summary.log](results/pinta-copr-11479367-summary.log)):

| Build log | Build platform | Network | NuGet packages built | `%check` | RPM | Errors, mentions of nuget.org | rpmlint (fedora-review) |
|---|---|---|---|---|---|---|---|
| [Fedora 45 x86_64](results/pinta-copr-11479367-fedora-45-x86_64.log.gz) | x86_64 ([line 8](results/pinta-copr-11479367-summary.log#L8)) | off ([line 5](results/pinta-copr-11479367-summary.log#L5)) | 25, none missing ([line 14](results/pinta-copr-11479367-summary.log#L14)) | AppStream OK, 3.2 ([lines 17-18](results/pinta-copr-11479367-summary.log#L17-L18)) | `noarch` ([line 19](results/pinta-copr-11479367-summary.log#L19)) | none ([line 4](results/pinta-copr-11479367-summary.log#L4)) | 0 errors, 2 warnings ([review](results/pinta-copr-11479367-fedora-45-x86_64-review.txt#L172-L174)) |
| [Fedora 45 aarch64](results/pinta-copr-11479367-fedora-45-aarch64.log.gz) | aarch64 ([line 26](results/pinta-copr-11479367-summary.log#L26)) | off ([line 23](results/pinta-copr-11479367-summary.log#L23)) | 25, none missing ([line 32](results/pinta-copr-11479367-summary.log#L32)) | AppStream OK, 3.2 ([lines 35-36](results/pinta-copr-11479367-summary.log#L35-L36)) | `noarch` ([line 37](results/pinta-copr-11479367-summary.log#L37)) | none ([line 22](results/pinta-copr-11479367-summary.log#L22)) | 0 errors, 2 warnings ([review](results/pinta-copr-11479367-fedora-45-aarch64-review.txt#L172-L174)) |
| [Fedora 45 ppc64le](results/pinta-copr-11479367-fedora-45-ppc64le.log.gz) | ppc64le ([line 44](results/pinta-copr-11479367-summary.log#L44)) | off ([line 41](results/pinta-copr-11479367-summary.log#L41)) | 25, none missing ([line 50](results/pinta-copr-11479367-summary.log#L50)) | AppStream OK, 3.2 ([lines 53-54](results/pinta-copr-11479367-summary.log#L53-L54)) | `noarch` ([line 55](results/pinta-copr-11479367-summary.log#L55)) | none ([line 40](results/pinta-copr-11479367-summary.log#L40)) | 0 errors, 2 warnings ([review](results/pinta-copr-11479367-fedora-45-ppc64le-review.txt#L172-L174)) |
| [Fedora 45 s390x](results/pinta-copr-11479367-fedora-45-s390x.log.gz) | s390x ([line 62](results/pinta-copr-11479367-summary.log#L62)) | off ([line 59](results/pinta-copr-11479367-summary.log#L59)) | 25, none missing ([line 68](results/pinta-copr-11479367-summary.log#L68)) | AppStream OK, 3.2 ([lines 71-72](results/pinta-copr-11479367-summary.log#L71-L72)) | `noarch` ([line 73](results/pinta-copr-11479367-summary.log#L73)) | none ([line 58](results/pinta-copr-11479367-summary.log#L58)) | 0 errors, 2 warnings ([review](results/pinta-copr-11479367-fedora-45-s390x-review.txt#L172-L174)) |
| [Rawhide x86_64](results/pinta-copr-11479367-fedora-rawhide-x86_64.log.gz) | x86_64 ([line 80](results/pinta-copr-11479367-summary.log#L80)) | off ([line 77](results/pinta-copr-11479367-summary.log#L77)) | 25, none missing ([line 86](results/pinta-copr-11479367-summary.log#L86)) | AppStream OK, 3.2 ([lines 89-90](results/pinta-copr-11479367-summary.log#L89-L90)) | `noarch` ([line 91](results/pinta-copr-11479367-summary.log#L91)) | none ([line 76](results/pinta-copr-11479367-summary.log#L76)) | 0 errors, 2 warnings ([review](results/pinta-copr-11479367-fedora-rawhide-x86_64-review.txt#L172-L174)) |
| [Rawhide aarch64](results/pinta-copr-11479367-fedora-rawhide-aarch64.log.gz) | aarch64 ([line 98](results/pinta-copr-11479367-summary.log#L98)) | off ([line 95](results/pinta-copr-11479367-summary.log#L95)) | 25, none missing ([line 104](results/pinta-copr-11479367-summary.log#L104)) | AppStream OK, 3.2 ([lines 107-108](results/pinta-copr-11479367-summary.log#L107-L108)) | `noarch` ([line 109](results/pinta-copr-11479367-summary.log#L109)) | none ([line 94](results/pinta-copr-11479367-summary.log#L94)) | 0 errors, 2 warnings ([review](results/pinta-copr-11479367-fedora-rawhide-aarch64-review.txt#L172-L174)) |
| [Rawhide ppc64le](results/pinta-copr-11479367-fedora-rawhide-ppc64le.log.gz) | ppc64le ([line 116](results/pinta-copr-11479367-summary.log#L116)) | off ([line 113](results/pinta-copr-11479367-summary.log#L113)) | 25, none missing ([line 122](results/pinta-copr-11479367-summary.log#L122)) | AppStream OK, 3.2 ([lines 125-126](results/pinta-copr-11479367-summary.log#L125-L126)) | `noarch` ([line 127](results/pinta-copr-11479367-summary.log#L127)) | none ([line 112](results/pinta-copr-11479367-summary.log#L112)) | 0 errors, 2 warnings ([review](results/pinta-copr-11479367-fedora-rawhide-ppc64le-review.txt#L172-L174)) |
| [Rawhide s390x](results/pinta-copr-11479367-fedora-rawhide-s390x.log.gz) | s390x ([line 134](results/pinta-copr-11479367-summary.log#L134)) | off ([line 131](results/pinta-copr-11479367-summary.log#L131)) | 25, none missing ([line 140](results/pinta-copr-11479367-summary.log#L140)) | AppStream OK, 3.2 ([lines 143-144](results/pinta-copr-11479367-summary.log#L143-L144)) | `noarch` ([line 145](results/pinta-copr-11479367-summary.log#L145)) | none ([line 130](results/pinta-copr-11479367-summary.log#L130)) | 0 errors, 2 warnings ([review](results/pinta-copr-11479367-fedora-rawhide-s390x-review.txt#L172-L174)) |

- The eight RPMs have 281 files, the 10 license files and the same License tag
  ([pinta-copr-11479367-license-files.txt](results/pinta-copr-11479367-license-files.txt)).
- The RPMs built on aarch64, ppc64le and s390x are the same as the RPM built on x86_64, except
  `Pinta.deps.json`, as in step 8: all the `.dll` files have the same SHA-256
  ([pinta-copr-11479367-compare.txt](results/pinta-copr-11479367-compare.txt)).
- licensecheck finds the same licenses as for release 1. Only the lines of the files that release 2
  removes are gone: Mono.Cecil's test folders and the `.DS_Store` file
  ([pinta-copr-11479367-licensecheck-diff.txt](results/pinta-copr-11479367-licensecheck-diff.txt)).

### Limits

- The Mono Packaging Guidelines put Mono assemblies in `/usr/lib/PACKAGENAME`
  ([Mono.adoc, line 5](https://forge.fedoraproject.org/packaging/guidelines/src/commit/0def45366b293792d1d58f906dcd68ecec049d83/guidelines/modules/ROOT/pages/Mono.adoc#L5)). I found no rule like this for .NET. Pinta now works
  from `/usr/lib/pinta` and from `/usr/share/pinta`. On the dotnet-sig list, on 14 December:
  - Tom Deseyn would use `/usr/share`, as rpmlint suggests ([his mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/4WBCCEV3VZ6UT27IYKLYDIZSKKDY42R2/)).
  - Michael Cronenworth is not sure that `/usr/share` would pass the package review, because the
    assemblies are still binaries, and suggests a ticket to the Packaging Committee
    ([his mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/HUIADCQSCZ6NQPXWV4FFHLMMCS5HBGXC/)).
  - Tom then suggests to pick one, and to change it after the feedback of the reviewers
    ([his mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/OLAEI3ME6IYWKV7BTU73AK6JYA22LFJA/)).

  The spec uses `/usr/share/pinta`. The choice is still open: on 15 December, I asked the Packaging
  Committee in [ticket 1590](https://forge.fedoraproject.org/packaging/guidelines/issues/1590).
- I tested the user interface by hand, in French, once.

## Step 12: without Fedora's internal packages (17 December 2026)

Up to release 3, the spec took a few NuGet packages from `dotnet-sdk-10.0-source-built-artifacts`
and `dotnet-sdk-11.0-source-built-artifacts`. On the dotnet-sig list, Omair Majid wrote that their
contents are meant for internal use, and that a package that depends on them "might break
unexpectedly at some point" ([his mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/WTOUL5RKM727Q4YYHQJLWEVAQ3IZHWAM/)).
Release 4 of the spec does not use them. Release 5 fixes the build on ppc64le and s390x.

The AI assistant ran the local builds, the comparisons, the sharpziplib test and the start test of
this step in its own workspace, a Linux container. It also made the SDK file lists, the dnf output
and the comparison of the Copr RPMs there.

### What changes in the spec

Links to the spec and the script of release 5 (commit 145cc1f).

| Change | Why |
|---|---|
| System.CommandLine 3.0.0 is built from its source, tag v3.0.0 ([spec, lines 35-36](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/pinta.spec#L35-L36) and [line 87](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/pinta.spec#L87)), without Arcade ([system-commandline-without-arcade.patch](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/system-commandline-without-arcade.patch)) | Release 3 took System.CommandLine 3.0.0 from the internal packages ([list, line 600](results/fedora45-source-built-packages.txt#L600)). Arcade, the build tooling of .NET's repositories, is in these packages too ([list, lines 175-176](results/fedora45-source-built-packages.txt#L175-L176)). |
| It is public-signed with the public key of the package on nuget.org: Arcade's `35MSSharedLib1024.snk` ([spec, lines 88-90](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/pinta.spec#L88-L90)) | The same identity as in release 3: 3.0.0.0, public key token `31bf3856ad364e35` ([compare, lines 41-76](results/pinta-release-5-compare.txt#L41-L76)) |
| GirTool uses System.CommandLine 3.0.0 ([girtool-system-commandline-3.0.patch](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/girtool-system-commandline-3.0.patch)) | In release 3, GirTool used System.CommandLine 2.0.15, which also came from the internal packages ([list, line 599](results/fedora45-source-built-packages.txt#L599)). |
| Microsoft.CodeAnalysis is packed from the C# compiler DLLs of each .NET SDK, `sdk/VERSION/Roslyn/bincore` ([build-dependencies.sh, lines 253-274](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/build-dependencies.sh#L253-L274)) | The source generators and GirTool need it, only during the build. Omair Majid: "This seems like the least-bad choice among the available options" ([his mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/LBB2SBB5LH4HO6OAIN4OF42HQM7WAXST/)) |
| Tmds.DBus.Protocol does not reference System.IO.Pipelines on net10.0 ([tmds-dbus-protocol-pipelines.patch](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/tmds-dbus-protocol-pipelines.patch)) | System.IO.Pipelines came from the internal packages ([list, line 647](results/fedora45-source-built-packages.txt#L647)), and the .NET 10 shared framework already has it. NuGet said so in release 2, with warning [NU1510](https://learn.microsoft.com/en-us/nuget/reference/errors-and-warnings/nu1510) ([Copr log of step 11](results/pinta-copr-11479367-fedora-45-x86_64.log.gz), line 4683). |
| `DeterministicTimestamp` on every `dotnet pack` ([build-dependencies.sh, lines 25-35](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/build-dependencies.sh#L25-L35)) | The sha512 values in `Pinta.deps.json` changed from one build to the next (steps 8 and 11). Omair Majid suggested this property ([his mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/SA37D7PGYUI3HEBAS2SBIY2LIOSMB7RY/)). |
| `bundled()` names without the `nuget-` prefix ([spec, lines 158-178](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/pinta.spec#L158-L178)) | The [bundling guidelines](https://docs.fedoraproject.org/en-US/packaging-guidelines/#bundling), and Omair Majid ([his first mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/SI2ERMEXHGVCIETCAG6Q67VPTQ5DUV2U/), [his second mail](https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/LBB2SBB5LH4HO6OAIN4OF42HQM7WAXST/)) |
| Release 5: System.CommandLine, Tmds.DBus.Protocol and Serilog are built without Microsoft.NET.ILLink.Tasks ([build-dependencies.sh, lines 43-50](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/build-dependencies.sh#L43-L50)) | Fedora's .NET SDKs have this package on x86_64 and aarch64, but not on ppc64le and s390x ([file lists](results/fedora45-dotnet-sdk-library-packs.txt)). So release 4 failed there with NU1101 (Copr build 11543114: [ppc64le log](results/pinta-copr-11543114-fedora-45-ppc64le.log.gz), line 2495; [s390x log](results/pinta-copr-11543114-fedora-45-s390x.log.gz), line 2485). The package is left out on every architecture, so that the noarch RPM is the same on all of them. Tmds.DBus.Protocol.dll loses its `IsTrimmable` and `IsAotCompatible` metadata; System.CommandLine.dll had none in release 3 ([compare, lines 41-73](results/pinta-release-5-compare.txt#L41-L73)). As far as I know, only trimming and AOT compilation use this metadata, and Pinta uses neither. |

### Checks

In a Fedora 45 container without network, after `rpm -e --nodeps` of the two internal packages
([test-pinta-rpm-without-artifacts.sh](scripts/test-pinta-rpm-without-artifacts.sh); main lines of
the log in [pinta-release-5-build-summary.log](results/pinta-release-5-build-summary.log)):

| Check | Result |
|---|---|
| The two internal packages | Not installed ([summary, lines 5-8](results/pinta-release-5-build-summary.log#L5-L8)) |
| Build | OK in 265 seconds; 30 packages in the rebuilt feed, none missing; `Pinta.dll --version` gives 3.2 in `%check` ([summary, lines 50-54](results/pinta-release-5-build-summary.log#L50-L54)) |
| A second build in the same build folder, with Microsoft.NET.ILLink.Tasks removed from the SDK, like on ppc64le and s390x ([summary](results/pinta-release-5-build-no-illink-summary.log)) | The same 278 files as the first build, byte for byte ([compare, lines 1-4](results/pinta-release-5-compare.txt#L1-L4)) |
| Compared with release 3 ([compare-pinta-release-5.sh](scripts/compare-pinta-release-5.sh), with [AssemblyShape](scripts/AssemblyShape/Program.cs) and [AssemblyIdentity](scripts/AssemblyIdentity/Program.cs)) | The same list of 278 files. 29 of the 30 DLLs have the same number of types and methods, the same IL size and the same public API. System.CommandLine.dll has the same public API, but it is a net10.0 build ([compare, lines 6-55](results/pinta-release-5-compare.txt#L6-L55)). Without the sha512 values, `Pinta.deps.json` differs only for System.CommandLine ([lines 79-128](results/pinta-release-5-compare.txt#L79-L128)). |
| Compared with System.CommandLine 3.0.0 on nuget.org | Its `lib/net10.0` DLL has the same number of types and methods and the same public API. Its strong-name signature is not all zeros; the DLLs of release 3 and release 5 are public-signed, with a signature of zeros ([compare, lines 132-158](results/pinta-release-5-compare.txt#L132-L158), [strong_name_signature.py](scripts/strong_name_signature.py)). |
| rpmlint | 0 errors, the same 2 warnings ([pinta-release-5-rpmlint.txt](results/pinta-release-5-rpmlint.txt)) |
| The RPM of Copr build 11543864 (Fedora 45, x86_64), installed with dnf in a new Fedora 45 container | No Mono package and no .NET SDK in the container. Pinta starts and opens an image ([log](results/pinta-release-5-gui.log), [capture](results/pinta-release-5-gui.png), [test-pinta-rpm-start.sh](scripts/test-pinta-rpm-start.sh)). |

### In Copr

[Build 11543864](https://copr.fedorainfracloud.org/coprs/nossiffe/pinta-from-source/build/11543864/)
builds the source RPM of release 5 in the eight chroots of step 11: Fedora 45 and Rawhide, on x86_64,
aarch64, ppc64le and s390x, with internet access off. Main lines of the eight logs in
[pinta-copr-11543864-summary.log](results/pinta-copr-11543864-summary.log):

| Chroot | Network | Internal packages | Rebuilt feed | `Pinta.dll --version` in `%check` | fedora-review |
|---|---|---|---|---|---|
| [Fedora 45 x86_64](results/pinta-copr-11543864-fedora-45-x86_64.log.gz) | off ([line 5](results/pinta-copr-11543864-summary.log#L5)) | none ([line 4](results/pinta-copr-11543864-summary.log#L4)) | 30, none missing ([line 12](results/pinta-copr-11543864-summary.log#L12)) | 3.2 ([line 16](results/pinta-copr-11543864-summary.log#L16)) | [review](results/pinta-copr-11543864-fedora-45-x86_64-review.txt) |
| [Fedora 45 aarch64](results/pinta-copr-11543864-fedora-45-aarch64.log.gz) | off ([line 21](results/pinta-copr-11543864-summary.log#L21)) | none ([line 20](results/pinta-copr-11543864-summary.log#L20)) | 30, none missing ([line 28](results/pinta-copr-11543864-summary.log#L28)) | 3.2 ([line 32](results/pinta-copr-11543864-summary.log#L32)) | [review](results/pinta-copr-11543864-fedora-45-aarch64-review.txt) |
| [Fedora 45 ppc64le](results/pinta-copr-11543864-fedora-45-ppc64le.log.gz) | off ([line 37](results/pinta-copr-11543864-summary.log#L37)) | none ([line 36](results/pinta-copr-11543864-summary.log#L36)) | 30, none missing ([line 44](results/pinta-copr-11543864-summary.log#L44)) | 3.2 ([line 48](results/pinta-copr-11543864-summary.log#L48)) | [review](results/pinta-copr-11543864-fedora-45-ppc64le-review.txt) |
| [Fedora 45 s390x](results/pinta-copr-11543864-fedora-45-s390x.log.gz) | off ([line 53](results/pinta-copr-11543864-summary.log#L53)) | none ([line 52](results/pinta-copr-11543864-summary.log#L52)) | 30, none missing ([line 60](results/pinta-copr-11543864-summary.log#L60)) | 3.2 ([line 64](results/pinta-copr-11543864-summary.log#L64)) | [review](results/pinta-copr-11543864-fedora-45-s390x-review.txt) |
| [Rawhide x86_64](results/pinta-copr-11543864-fedora-rawhide-x86_64.log.gz) | off ([line 69](results/pinta-copr-11543864-summary.log#L69)) | none ([line 68](results/pinta-copr-11543864-summary.log#L68)) | 30, none missing ([line 76](results/pinta-copr-11543864-summary.log#L76)) | 3.2 ([line 80](results/pinta-copr-11543864-summary.log#L80)) | [review](results/pinta-copr-11543864-fedora-rawhide-x86_64-review.txt) |
| [Rawhide aarch64](results/pinta-copr-11543864-fedora-rawhide-aarch64.log.gz) | off ([line 85](results/pinta-copr-11543864-summary.log#L85)) | none ([line 84](results/pinta-copr-11543864-summary.log#L84)) | 30, none missing ([line 92](results/pinta-copr-11543864-summary.log#L92)) | 3.2 ([line 96](results/pinta-copr-11543864-summary.log#L96)) | [review](results/pinta-copr-11543864-fedora-rawhide-aarch64-review.txt) |
| [Rawhide ppc64le](results/pinta-copr-11543864-fedora-rawhide-ppc64le.log.gz) | off ([line 101](results/pinta-copr-11543864-summary.log#L101)) | none ([line 100](results/pinta-copr-11543864-summary.log#L100)) | 30, none missing ([line 108](results/pinta-copr-11543864-summary.log#L108)) | 3.2 ([line 112](results/pinta-copr-11543864-summary.log#L112)) | [review](results/pinta-copr-11543864-fedora-rawhide-ppc64le-review.txt) |
| [Rawhide s390x](results/pinta-copr-11543864-fedora-rawhide-s390x.log.gz) | off ([line 117](results/pinta-copr-11543864-summary.log#L117)) | none ([line 116](results/pinta-copr-11543864-summary.log#L116)) | 30, none missing ([line 124](results/pinta-copr-11543864-summary.log#L124)) | 3.2 ([line 128](results/pinta-copr-11543864-summary.log#L128)) | [review](results/pinta-copr-11543864-fedora-rawhide-s390x-review.txt) |

In every log: 0 lines with `source-built-artifacts`, 0 lines with `nuget.org`, 0 lines with
`: error `. For every source with a URL, Source12 and Source13 included, fedora-review finds the
same SHA-256 as upstream ([review, lines 199-239](results/pinta-copr-11543864-fedora-45-x86_64-review.txt#L199-L239)),
and rpmlint gives 0 errors and 2 warnings
([line 174](results/pinta-copr-11543864-fedora-45-x86_64-review.txt#L174)).

The RPMs of the eight chroots, compared with the one of Fedora 45 x86_64
([pinta-copr-11543864-compare.txt](results/pinta-copr-11543864-compare.txt)):

- The 30 DLLs are the same on the four architectures.
- The RPMs of Fedora 45 and Rawhide built on x86_64 have the same 278 files, byte for byte
  ([compare, lines 131-137](results/pinta-copr-11543864-compare.txt#L131-L137)).
- Between architectures, only `Pinta.deps.json` differs: the `sha512` values of 2 of the 30
  libraries in this file, GirCore.GObject-2.0 and GirCore.Gtk-4.0
  ([compare, lines 5-45](results/pinta-copr-11543864-compare.txt#L5-L45)). In release 2, the values
  of 21 libraries differed ([step 11](results/pinta-copr-11479367-compare.txt#L13)). These two are
  the only libraries in `Pinta.deps.json` with a source generator in `analyzers/` (Tmds.DBus.Generator
  has one too, but it is not in this file)
  ([GObject-2.0.csproj, lines 18-20](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/src/Libs/GObject-2.0/GObject-2.0.csproj#L18-L20),
  [Gtk-4.0.csproj, lines 14-16](https://github.com/gircore/gir.core/blob/7a4bb23b39f3fba529f137e1fec9fcf1446a2af8/src/Libs/Gtk-4.0/Gtk-4.0.csproj#L14-L16)),
  and the generators build against the Microsoft.CodeAnalysis packages made from the SDK's
  compiler. In Fedora 45's `dotnet-sdk-10.0` 10.0.115, `Microsoft.CodeAnalysis.dll` and
  `Microsoft.CodeAnalysis.CSharp.dll` in `Roslyn/bincore` have the same MVID on x86_64 and aarch64,
  but not the same size ([fedora45-roslyn-bincore-x86_64-aarch64.txt](results/fedora45-roslyn-bincore-x86_64-aarch64.txt)).
  My guess is that this is the cause; I did not check it further.

### Fedora's sharpziplib

Fedora 45 has `sharpziplib` 1.3.3, the version that Pinta uses, but built with Mono, and it requires
`mono-core` ([package page](https://packages.fedoraproject.org/pkgs/sharpziplib/sharpziplib/fedora-45.html#dependencies)).
In Pinta, only Mono.Addins.Setup uses SharpZipLib, for add-in packages ([Pinta.deps.json](results/sharpziplib-in-pinta.txt)). With the build folder and the
RPM of release 3, I rebuilt Mono.Addins.Setup against Fedora's DLL, then built and installed an
add-in package with it ([test-sharpziplib-fedora.sh](scripts/test-sharpziplib-fedora.sh),
[AddinPackageTest](scripts/AddinPackageTest/Program.cs)). The result is the same as with Pinta's own
copy ([log: set a is Pinta's copy, lines 35-74; set b is Fedora's DLL, lines 75-114](results/sharpziplib-fedora-test.log#L35-L114)).
But on Fedora 45 with Pinta's requirements already installed, `dnf install sharpziplib` adds 12
packages without weak dependencies, 8 of them `mono-*` packages: 97 MiB
([dnf output](results/sharpziplib-fedora-dnf.txt)). Pinta's own copy is 0.2 MiB
([size](results/sharpziplib-in-pinta.txt)). So Pinta keeps its own copy.

### Limits

- Source12 and Source13 come from GitHub, but the proxy of the assistant's workspace blocks GitHub's
  archive downloads. The assistant made Source12 with `git archive | gzip -n`, which gives the same
  SHA-256 as GitHub for the 10 other GitHub sources of the spec, and took Source13 from a clone of
  dotnet/dotnet at the commit of the spec. In Copr, fedora-review downloads both from GitHub and
  finds the same SHA-256.
- The user interface was only tested by starting Pinta and opening an image.
- Without Arcade, System.CommandLine's messages are not translated (no satellite assemblies). The
  RPM of release 3 had no translations of these messages either.
- The first comment of build-dependencies.sh still names the library-packs folder
  (Microsoft.NET.ILLink.Tasks) as a package source
  ([lines 6-7](https://github.com/Nossiffe/dotnet-fedora-feasibility/blob/145cc1f77296e3d2b963f22806d52ca24dd3b58b/packaging/pinta/build-dependencies.sh#L6-L7)).
  Since release 5, no package comes from this folder. I will fix the comment in the next release.

## What I learned

- Rebuilding SharpZipLib with its strong-name key fails on Fedora 45 (`invalid digest`).
  `-p:PublicSign=true` works.
- I had to build multi-target libraries with one target framework at a time.
- The GirCore generator needs 8 NuGet packages (see [gircore-test.log](results/gircore-test.log)).
  In Fedora 45's packages, Roslyn is only there in preview versions (5.0.0-2 and 5.12.0-1), and
  System.CommandLine in versions 2.0.15 and 3.0.0 (the generator uses 2.0.0-beta4). OneOf, StrongInject,
  Serilog and Serilog.Sinks.Console are not there ([list](results/fedora45-source-built-packages.txt)).
- 17 of the 22 libraries of Pinta have a PDB with Source Link and the compilation options:
  [pinta-rebuild.csv](results/pinta-rebuild.csv). Licenses: [pinta-licenses.csv](results/pinta-licenses.csv).
- Built for net10.0, most libraries need only Fedora's .NET SDK, or a few packages from Fedora.
- A source generator built for netstandard2.0 needs packages that Fedora does not have.
- For each source generator, I used the Roslyn version of the C# compiler that runs it: Fedora's
  .NET 10 SDK for the GirCore generators used by Pinta, Fedora's .NET 11 SDK for GirTool.
- With Docker Desktop on WSL, in my first runs, mounting `/mnt/wslg` or `/mnt/wslg/.X11-unix` in a
  container failed ("timed out waiting for /mnt/wslg to be automounted"). Mounting `/tmp/.X11-unix`
  works ([log, lines 35-37](results/pinta-gui.log#L35-L37)).

## About the comparison

[AssemblyShape](scripts/AssemblyShape/Program.cs) counts the types, the methods and the IL bytes,
and lists the public API: every public or protected type, method and field, with full signatures
([PublicApiReader.cs](scripts/AssemblyShape/PublicApiReader.cs)). It writes the list to a file and
hashes it. Type names are written without their assembly, so that a .NET Standard build and a
.NET 10 build of the same code give the same list. It does not compare attributes, parameter names,
default values and constant values.

So "same" means "same public API", not "identical binary". The numbers of types and of IL bytes can
be different (the rebuilt DLLs target net10.0, and a newer compiler builds them).

On 7 December, the tool only hashed the names of the public methods of the public types.

## Not done yet

- Test more of Pinta's user interface: other tools, effects and file formats, and the features that
  use D-Bus.
- When the package moves to a release of Pinta: check the release's OpenPGP signature, in
  `pinta-generate-tarball.sh` ([pinta-source-signatures.md](results/pinta-source-signatures.md)).
- The folder of Pinta's assemblies: `/usr/share/pinta` or `/usr/lib/pinta` (step 11, limits).
  Asked to the Packaging Committee in
  [ticket 1590](https://forge.fedoraproject.org/packaging/guidelines/issues/1590) (15 December 2026).
- Ask Pinta and Mono.Addins to ship the text of Apache-2.0 (step 10). Until then, the package ships
  a copy of it. Pinta: asked in [issue 2420](https://github.com/PintaProject/Pinta/issues/2420)
  (14 December 2026). Mono.Addins: it cannot be asked, because its repository is archived and
  read-only since 4 September 2024 ([mono/mono-addins](https://github.com/mono/mono-addins)).
- The package review: [bug 2599945](https://bugzilla.redhat.com/show_bug.cgi?id=2599945), opened on
  15 December 2026 with release 3 of the spec. It waits for a reviewer and a sponsor. It does not
  have release 5 yet (step 12).
- The net11.0 builds of the GirCore libraries (Pinta does not use them).

## Run it yourself

You need Docker or Podman on x86_64.

```bash
# Step 1
./scripts/test-pinta-fedora.sh docker --rebuild-sharpziplib 2>&1 | tee pinta-test.log
./scripts/test-gircore-fedora.sh docker 2>&1 | tee gircore-test.log

# Step 2: the first script gets the sources and Fedora's packages (and needs nuget.org to list what
# each library uses), the second one rebuilds with Fedora's packages only.
./scripts/test-pinta-deps-fedora.sh docker 2>&1 | tee pinta-deps.log
./scripts/test-pinta-deps-fedora-only.sh docker 2>&1 | tee pinta-deps-fedora-only.log

# Step 3, from the same folder (it reuses the folders of step 2)
./scripts/test-gircore-libs-fedora-only.sh docker 2>&1 | tee gircore-libs-fedora-only.log
./scripts/test-girtool-fedora-only.sh docker 2>&1 | tee girtool-fedora-only.log

# Step 4, from the same folder
./scripts/test-pinta-from-source-fedora-only.sh docker 2>&1 | tee pinta-from-source-fedora-only.log

# Step 5, from the same folder, on a desktop with an X11 display (for example WSLg on Windows 11)
./scripts/test-pinta-gui.sh docker 2>&1 | tee pinta-gui.log

# Step 6 needs nothing from the earlier steps. mock needs a privileged container.
# These scripts build the spec in packaging/pinta.
./scripts/test-pinta-rpm.sh docker 2>&1 | tee pinta-rpm-mock.log
./scripts/test-pinta-rpm-offline.sh docker 2>&1 | tee pinta-rpm-offline.log
./scripts/test-pinta-gui.sh docker rpm 2>&1 | tee pinta-rpm-gui.log

# Step 9 and step 11, after step 6, from the same folder. Without a folder, test-pinta-gui.sh
# starts Pinta from the folder where the RPM puts it.
./scripts/test-pinta-translations.sh docker 2>&1 | tee pinta-translations-cli.log
./scripts/test-pinta-gui.sh docker rpm /usr/lib/pinta fr_FR.UTF-8
./scripts/test-pinta-gui.sh docker rpm /usr/share/pinta fr_FR.UTF-8
./scripts/test-pinta-gui.sh docker rpm /usr/lib64/pinta fr_FR.UTF-8

# Step 12. IMAGE: Fedora 45 with rpm-build and the BuildRequires of the spec. TOP: an rpmbuild
# folder with SPECS/pinta.spec and every Source and Patch in SOURCES/. Then extract the two RPMs,
# the RPM of release 3 and System.CommandLine 3.0.0 from nuget.org, and compare them.
./scripts/test-pinta-rpm-without-artifacts.sh docker IMAGE TOP build-a
./scripts/test-pinta-rpm-without-artifacts.sh docker IMAGE TOP build-b no-illink
./scripts/compare-pinta-release-5.sh RPM-A-FILES RPM-B-FILES RELEASE-3-FILES NUGET-PACKAGE-FILES
./scripts/test-pinta-rpm-start.sh docker build-a/top/RPMS/noarch/pinta-*.noarch.rpm pinta-start.png
```

On the machine itself, compare-pinta-release-5.sh needs the .NET SDK and Python 3, and
test-pinta-rpm-start.sh needs Xvfb and ImageMagick (`import`). The sharpziplib test of step 12 runs
in a container that has the .NET SDKs: its inputs are listed at the top of
[test-sharpziplib-fedora.sh](scripts/test-sharpziplib-fedora.sh).

For the comparison of the icons, get the sources listed at the top of
[pinta-icons-compare.txt](results/pinta-icons-compare.txt), then (this needs Pillow):

```bash
python3 scripts/compare_png_images.py <Pinta's source folder> <OpenPDN's source folder> "Paint.NET 3.36.7"
```

For step 7, upload the source RPM from `pinta-rpm/results/` to a Copr project with the
`fedora-45-x86_64` and `fedora-rawhide-x86_64` chroots, internet access off, and fedora-review on.
For step 8, add the `fedora-45-aarch64` and `fedora-rawhide-aarch64` chroots, then compare two of
the built RPMs (this needs `rpm2archive`, from the rpm package):

```bash
python3 scripts/compare_noarch_rpms.py <RPM built on x86_64> <RPM built on aarch64>
```

The GirCore log in `results/` comes from an older version of the script: its last step failed
because the comparison tool needed network. It is fixed now, and I ran the comparison by hand
([gircore-glib-comparison.txt](results/gircore-glib-comparison.txt)).

I wrote these scripts and this README with help from an AI assistant. I ran the builds and the
tests on my computer. For step 10, the assistant also ran ScanCode and the scripts of the license
review, and made the clean archive a second time, in its own workspace. For step 12, the assistant
ran the local builds, the comparisons, the sharpziplib test and the start test in its own workspace,
and also made the SDK file lists, the dnf output and the comparison of the Copr RPMs there.

License: [MIT](LICENSE).
