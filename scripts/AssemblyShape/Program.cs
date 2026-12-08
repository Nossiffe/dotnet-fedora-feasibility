// Prints the shape of an assembly (types, methods, IL size, public API) so that an
// upstream NuGet assembly and an assembly rebuilt from source can be compared.
//
// public_surface is a hash of the public API: every type, method and field visible outside the
// assembly, with full signatures (see PublicApiReader). Two assemblies with the same hash have the same API.
//
// Usage: AssemblyShape <assembly.dll> [file to write the public API to, one line per type or member]

using System.Reflection.Metadata;
using System.Reflection.PortableExecutable;
using System.Security.Cryptography;
using System.Text;

var assemblyPath = args[0];
var apiListPath = args.Length > 1 ? args[1] : null;

using var stream = File.OpenRead(assemblyPath);
using var peReader = new PEReader(stream);

var metadataReader = peReader.GetMetadataReader();
var apiLines = new PublicApiReader(metadataReader).ReadApiLines();
var totalIlBytes = 0;

foreach (var methodHandle in metadataReader.MethodDefinitions)
{
    var method = metadataReader.GetMethodDefinition(methodHandle);

    if (method.RelativeVirtualAddress != 0)
    {
        totalIlBytes += peReader.GetMethodBody(method.RelativeVirtualAddress).Size;
    }
}

var apiText = string.Join("\n", apiLines);
var publicSurfaceHash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(apiText)))[..16];

if (apiListPath != null)
{
    File.WriteAllLines(apiListPath, apiLines);
}

Console.WriteLine($"types={metadataReader.TypeDefinitions.Count} methods={metadataReader.MethodDefinitions.Count} il_bytes={totalIlBytes} public_members={apiLines.Count} public_surface={publicSurfaceHash}");
