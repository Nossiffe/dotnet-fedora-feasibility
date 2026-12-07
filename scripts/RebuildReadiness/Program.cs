// Checks, for every package of a NuGet global-packages folder, whether its assemblies
// carry what a rebuild from source needs: a portable PDB (embedded, shipped or in the
// symbol package), Source Link, and the compilation options recorded by Roslyn.
//
// Usage: RebuildReadiness <packages-folder> <snupkg-cache-folder> <output.csv>

using System.IO.Compression;
using System.Reflection.Metadata;
using System.Reflection.PortableExecutable;
using RebuildReadiness;

var sourceLinkGuid = new Guid("CC110556-A091-4D38-9FEC-25AB9A351A6A");
var compilationOptionsGuid = new Guid("B5FEEC05-8CD0-4A83-96DA-466284BB4BD8");
var metadataReferencesGuid = new Guid("7E4D4708-096E-4C5C-AEDA-CB10BA6A740D");

var packagesFolder = args[0];
var snupkgCacheFolder = args[1];
var outputCsvPath = args[2];

var reports = new List<AssemblyReport>();

foreach (var packageFolder in Directory.GetDirectories(packagesFolder))
{
    foreach (var versionFolder in Directory.GetDirectories(packageFolder))
    {
        var packageId = Path.GetFileName(packageFolder);
        var packageVersion = Path.GetFileName(versionFolder);
        var libFolder = Path.Combine(versionFolder, "lib");

        if (!Directory.Exists(libFolder))
        {
            continue;
        }

        var assemblyPath = PickRepresentativeAssembly(libFolder, packageId);

        if (assemblyPath is null)
        {
            continue;
        }

        var snupkgPath = Path.Combine(snupkgCacheFolder, $"{packageId}.{packageVersion}.snupkg");
        var report = InspectAssembly(packageId, packageVersion, versionFolder, assemblyPath, snupkgPath);

        reports.Add(report);
    }
}

WriteCsv(outputCsvPath, reports);
PrintSummary(reports);

return;

string? PickRepresentativeAssembly(string libFolder, string packageId)
{
    var assemblies = Directory.GetFiles(libFolder, "*.dll", SearchOption.AllDirectories)
        .OrderByDescending(path => path, StringComparer.OrdinalIgnoreCase)
        .ToList();

    var matchingName = assemblies.FirstOrDefault(path =>
        Path.GetFileNameWithoutExtension(path).Equals(packageId, StringComparison.OrdinalIgnoreCase));

    return matchingName ?? assemblies.FirstOrDefault();
}

AssemblyReport InspectAssembly(string packageId, string packageVersion, string versionFolder, string assemblyPath, string snupkgPath)
{
    using var assemblyStream = File.OpenRead(assemblyPath);
    using var peReader = new PEReader(assemblyStream);

    var debugEntries = peReader.ReadDebugDirectory();
    var isDeterministic = debugEntries.Any(entry => entry.Type == DebugDirectoryEntryType.Reproducible);
    var embeddedEntry = debugEntries.FirstOrDefault(entry => entry.Type == DebugDirectoryEntryType.EmbeddedPortablePdb);

    if (embeddedEntry.DataSize > 0)
    {
        using var embeddedProvider = peReader.ReadEmbeddedPortablePdbDebugDirectoryData(embeddedEntry);

        return BuildReport(packageId, packageVersion, assemblyPath, isDeterministic, "embedded", embeddedProvider.GetMetadataReader());
    }

    var pdbFileName = Path.ChangeExtension(Path.GetFileName(assemblyPath), ".pdb");
    var relativeAssemblyFolder = Path.GetRelativePath(versionFolder, Path.GetDirectoryName(assemblyPath)!);
    var shippedPdbPath = Path.Combine(Path.GetDirectoryName(assemblyPath)!, pdbFileName);

    if (File.Exists(shippedPdbPath) && IsPortablePdb(File.ReadAllBytes(shippedPdbPath)))
    {
        using var shippedProvider = MetadataReaderProvider.FromPortablePdbStream(File.OpenRead(shippedPdbPath));

        return BuildReport(packageId, packageVersion, assemblyPath, isDeterministic, "in-package", shippedProvider.GetMetadataReader());
    }

    if (File.Exists(snupkgPath) && new FileInfo(snupkgPath).Length > 0)
    {
        var symbolPdbBytes = ReadPdbFromSymbolPackage(snupkgPath, relativeAssemblyFolder, pdbFileName);

        if (symbolPdbBytes is not null && IsPortablePdb(symbolPdbBytes))
        {
            using var symbolProvider = MetadataReaderProvider.FromPortablePdbStream(new MemoryStream(symbolPdbBytes));

            return BuildReport(packageId, packageVersion, assemblyPath, isDeterministic, "symbol-package", symbolProvider.GetMetadataReader());
        }
    }

    return new AssemblyReport(packageId, packageVersion, assemblyPath, isDeterministic, "none", false, false, false);
}

byte[]? ReadPdbFromSymbolPackage(string snupkgPath, string relativeAssemblyFolder, string pdbFileName)
{
    using var archive = ZipFile.OpenRead(snupkgPath);

    var expectedPath = Path.Combine(relativeAssemblyFolder, pdbFileName).Replace('\\', '/');
    var entry = archive.Entries.FirstOrDefault(candidate => candidate.FullName.Equals(expectedPath, StringComparison.OrdinalIgnoreCase))
        ?? archive.Entries.FirstOrDefault(candidate => candidate.Name.Equals(pdbFileName, StringComparison.OrdinalIgnoreCase));

    if (entry is null)
    {
        return null;
    }

    using var entryStream = entry.Open();
    using var buffer = new MemoryStream();

    entryStream.CopyTo(buffer);

    return buffer.ToArray();
}

bool IsPortablePdb(byte[] pdbBytes)
{
    return pdbBytes.Length > 4
        && pdbBytes[0] == (byte)'B'
        && pdbBytes[1] == (byte)'S'
        && pdbBytes[2] == (byte)'J'
        && pdbBytes[3] == (byte)'B';
}

AssemblyReport BuildReport(string packageId, string packageVersion, string assemblyPath, bool isDeterministic, string pdbSource, MetadataReader pdbReader)
{
    var moduleDebugKinds = pdbReader
        .GetCustomDebugInformation(EntityHandle.ModuleDefinition)
        .Select(handle => pdbReader.GetGuid(pdbReader.GetCustomDebugInformation(handle).Kind))
        .ToHashSet();

    return new AssemblyReport(
        packageId,
        packageVersion,
        assemblyPath,
        isDeterministic,
        pdbSource,
        moduleDebugKinds.Contains(sourceLinkGuid),
        moduleDebugKinds.Contains(compilationOptionsGuid),
        moduleDebugKinds.Contains(metadataReferencesGuid));
}

void WriteCsv(string path, List<AssemblyReport> rows)
{
    var lines = new List<string>
    {
        "package_id,version,deterministic,pdb_source,source_link,compilation_options,metadata_references,readiness",
    };

    foreach (var row in rows)
    {
        lines.Add($"{row.PackageId},{row.PackageVersion},{row.IsDeterministic},{row.PdbSource},{row.HasSourceLink},{row.HasCompilationOptions},{row.HasMetadataReferences},{row.Readiness}");
    }

    File.WriteAllLines(path, lines);
}

void PrintSummary(List<AssemblyReport> rows)
{
    var groups = rows.GroupBy(row => IsMicrosoftOwned(row.PackageId) ? "Microsoft/System" : "tiers");

    Console.WriteLine($"packages with managed assemblies: {rows.Count}");

    foreach (var group in groups.OrderBy(group => group.Key))
    {
        Console.WriteLine($"[{group.Key}] {group.Count()} packages");

        foreach (var readiness in group.GroupBy(row => row.Readiness).OrderByDescending(readiness => readiness.Count()))
        {
            Console.WriteLine($"   {readiness.Key,-15} {readiness.Count(),4}");
        }

        var deterministicCount = group.Count(row => row.IsDeterministic);

        Console.WriteLine($"   deterministic   {deterministicCount,4}");
    }
}

bool IsMicrosoftOwned(string packageId)
{
    string[] prefixes = ["microsoft.", "system.", "runtime.", "netstandard."];

    return prefixes.Any(prefix => packageId.StartsWith(prefix, StringComparison.OrdinalIgnoreCase));
}
