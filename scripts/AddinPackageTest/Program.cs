// Builds an add-in package (.mpack, a zip file) with Mono.Addins.Setup, installs it into an empty
// add-in registry, and checks the installed files. Mono.Addins.Setup writes the package with
// SharpZipLib's ZipOutputStream and reads it with SharpZipLib's ZipFile, like Pinta's add-in manager.
//
// Usage: AddinPackageTest <empty work folder>

using System.Reflection;
using Mono.Addins;
using Mono.Addins.Setup;

var workDir = Path.GetFullPath(args[0]);
var sourceDir = Path.Combine(workDir, "addin-source");
var packageDir = Path.Combine(workDir, "packages");

Directory.CreateDirectory(sourceDir);
Directory.CreateDirectory(packageDir);

// A data file of about 1 MB, so that the zip entry is compressed in many blocks.
var payload = string.Join("\n", Enumerable.Range(0, 60000).Select(index => $"line {index} {index * 7919 % 10007}"));

File.WriteAllText(Path.Combine(sourceDir, "data.txt"), payload);
File.WriteAllText(Path.Combine(sourceDir, "TestAddin.addin.xml"), """
    <Addin id="TestAddin" namespace="PintaTest" version="1.0" name="Test add-in" category="Test">
      <Runtime>
        <Import file="data.txt" />
      </Runtime>
    </Addin>
    """);

// No startup folder: the registry uses the global add-in domain. With an empty startup folder,
// the domain stays unknown and the registry cannot read add-in files.
var registry = new AddinRegistry(
    Path.Combine(workDir, "config"),
    null,
    Path.Combine(workDir, "addins"));
var service = new SetupService(registry);
var status = new ConsoleProgressStatus(true);

// Like Pinta's MainWindow: update the registry before using the setup service.
registry.Update(status);

var packages = service.BuildPackage(status, packageDir, Path.Combine(sourceDir, "TestAddin.addin.xml"));

if (packages == null || packages.Length != 1)
{
    Console.WriteLine("FAIL: no package built");
    return 1;
}

Console.WriteLine($"package: {Path.GetFileName(packages[0])} ({new FileInfo(packages[0]).Length} bytes)");

var installed = service.Install(status, packages);

if (!installed)
{
    Console.WriteLine("FAIL: install returned false");
    return 1;
}

registry.Update(status);

var addin = registry.GetAddin("PintaTest.TestAddin,1.0");

if (addin == null)
{
    Console.WriteLine("FAIL: add-in not in the registry after install");
    return 1;
}

var installedData = Path.Combine(Path.GetDirectoryName(addin.AddinFile)!, "data.txt");

if (!File.Exists(installedData) || File.ReadAllText(installedData) != payload)
{
    Console.WriteLine($"FAIL: data.txt missing or different: {installedData}");
    return 1;
}

Console.WriteLine($"installed: {addin.Id} {addin.Version}, data.txt identical ({payload.Length} chars)");

foreach (var assembly in AppDomain.CurrentDomain.GetAssemblies())
{
    var name = assembly.GetName();

    if (name.Name is "ICSharpCode.SharpZipLib" or "Mono.Addins.Setup")
    {
        Console.WriteLine($"loaded: {name.Name} {name.Version} from {assembly.Location}");
    }
}

Console.WriteLine("PASS");
return 0;
