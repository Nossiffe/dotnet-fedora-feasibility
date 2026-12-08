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

The log is from the second run, with the final script.

Limits:

- I only tried a few tools, one effect and one file format.
- GTK draws with the CPU: the container has no access to the GPU ([log, lines 40-41](results/pinta-gui.log#L40-L41)).
- The container has no D-Bus session ([log, line 43](results/pinta-gui.log#L43)). Features that use D-Bus were not
  tested, for example the screenshot, which uses the desktop portal
  ([NewScreenshotAction.cs](https://github.com/PintaProject/Pinta/blob/4152e12c0e30be98db5ee2b21e188abde29ad650/Pinta/Actions/File/NewScreenshotAction.cs#L139-L141)).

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
- A build in Copr or Koji, from an RPM spec file.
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
```

The GirCore log in `results/` comes from an older version of the script: its last step failed
because the comparison tool needed network. It is fixed now, and I ran the comparison by hand
([gircore-glib-comparison.txt](results/gircore-glib-comparison.txt)).

I wrote these scripts and this README with help from an AI assistant. I ran all the tests myself.

License: [MIT](LICENSE).
