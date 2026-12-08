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

- GirCore with Fedora's packages only: 4 of the 8 packages of its generator are not in Fedora
  (OneOf, StrongInject, Serilog, Serilog.Sinks.Console), and it uses a preview version of
  System.CommandLine.
- Pinta itself, built from all the rebuilt packages.
- A build in Copr or Koji.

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
```

The GirCore log in `results/` comes from an older version of the script: its last step failed
because the comparison tool needed network. It is fixed now, and I ran the comparison by hand
([gircore-glib-comparison.txt](results/gircore-glib-comparison.txt)).

I wrote these scripts and this README with help from an AI assistant. I ran all the tests myself.

License: [MIT](LICENSE).
