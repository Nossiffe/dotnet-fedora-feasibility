# Building Pinta on Fedora without network: my tests

I wanted to know if a .NET app like [Pinta](https://github.com/PintaProject/Pinta) can be packaged
for Fedora. Fedora builds packages without network, and its
[Packaging Guidelines](https://docs.fedoraproject.org/en-US/packaging-guidelines/) do not allow
pre-built binaries ("No inclusion of pre-built binaries or libraries"). NuGet packages are
pre-built binaries.

So I tested two things, in Fedora 45 containers, with the .NET SDKs packaged by Fedora:

1. Can Pinta build without network, if its NuGet packages are copied to a local folder first?
2. Can some of these packages be rebuilt from source, with the same result as on nuget.org?

## What I got (7 December 2026)

- Pinta builds without network, using only a local folder with its 23 NuGet packages.
  0 errors, no native library. Log: [pinta-test.log](results/pinta-test.log)
- SharpZipLib 1.3.3, rebuilt from its source commit, has the same values as the DLL on nuget.org,
  except the IL size (10 bytes less). Log: [pinta-test.log](results/pinta-test.log)
- GirCore gives 14 of the 23 packages, and most of its code is generated. Without network, its
  generator builds, regenerates GLib from the GIR files (766 files), and GLib-2.0 builds. The rebuilt
  DLL has the same values as the one on nuget.org, IL size included.
  Logs: [gircore-test.log](results/gircore-test.log), [gircore-glib-comparison.txt](results/gircore-glib-comparison.txt)

| DLL | Types | Methods | IL bytes | Public members | Public surface |
|---|---|---|---|---|---|
| SharpZipLib, nuget.org | 156 | 1402 | 93973 | 946 | `904492F4FDDCC666` |
| SharpZipLib, rebuilt | 156 | 1402 | 93963 | 946 | `904492F4FDDCC666` |
| GLib-2.0, nuget.org | 1224 | 8601 | 180491 | 7136 | `139C1659BAD6BAE6` |
| GLib-2.0, rebuilt | 1224 | 8601 | 180491 | 7136 | `139C1659BAD6BAE6` |

## What I learned

- Rebuilding SharpZipLib with its strong-name key fails on Fedora 45 (`invalid digest`).
  `-p:PublicSign=true` works.
- I had to build multi-target libraries with one target framework at a time.
- The GirCore generator needs 8 NuGet packages. Roslyn (3 packages) and System.CommandLine are in
  the .NET 10 source-built artifacts, but in other versions. OneOf, StrongInject, Serilog and
  Serilog.Sinks.Console are not there. Details: [gircore-test.log](results/gircore-test.log) and
  [fedora-dotnet10-source-built-artifacts.txt](results/fedora-dotnet10-source-built-artifacts.txt)
  (from the Fedora package [dotnet-sdk-10.0-source-built-artifacts](https://packages.fedoraproject.org/pkgs/dotnet10.0/dotnet-sdk-10.0-source-built-artifacts/)).
- 17 of the 22 libraries of Pinta have a PDB with Source Link and the compilation options:
  [pinta-rebuild.csv](results/pinta-rebuild.csv). Licenses: [pinta-licenses.csv](results/pinta-licenses.csv).

## About the comparison

[AssemblyShape](scripts/AssemblyShape/Program.cs) counts the types, the methods and the IL bytes,
and hashes the sorted names of the public methods of the public types. It does not compare full
signatures. So "same values" means "very likely the same public API", not "identical binary".

## Not done yet

ParagonClipper, Mono.Addins, Mono.Cecil, the other GirCore libraries, the generator with the
versions shipped by Fedora, and a build in Copr or Koji.

## Run it yourself

You need Docker or Podman on x86_64.

```bash
./scripts/test-pinta-fedora.sh docker --rebuild-sharpziplib 2>&1 | tee pinta-test.log
./scripts/test-gircore-fedora.sh docker 2>&1 | tee gircore-test.log
```

The GirCore log in `results/` comes from an older version of the script: its last step failed
because the comparison tool needed network. It is fixed now, and I ran the comparison by hand
([gircore-glib-comparison.txt](results/gircore-glib-comparison.txt)).

I wrote these scripts and this README with help from an AI assistant. I ran all the tests myself.

License: [MIT](LICENSE).
