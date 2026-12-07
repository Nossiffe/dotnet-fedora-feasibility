// Prints the shape of an assembly (types, methods, IL size, public surface) so that an
// upstream NuGet assembly and an assembly rebuilt from source can be compared.
//
// Usage: AssemblyShape <assembly.dll>

using System.Reflection;
using System.Reflection.Metadata;
using System.Reflection.PortableExecutable;
using System.Security.Cryptography;
using System.Text;

var assemblyPath = args[0];

using var stream = File.OpenRead(assemblyPath);
using var peReader = new PEReader(stream);

var reader = peReader.GetMetadataReader();
var publicMembers = new List<string>();
var totalIlBytes = 0;

foreach (var typeHandle in reader.TypeDefinitions)
{
    var type = reader.GetTypeDefinition(typeHandle);
    var visibility = type.Attributes & TypeAttributes.VisibilityMask;

    if (visibility != TypeAttributes.Public)
    {
        continue;
    }

    var typeName = $"{reader.GetString(type.Namespace)}.{reader.GetString(type.Name)}";

    foreach (var methodHandle in type.GetMethods())
    {
        var method = reader.GetMethodDefinition(methodHandle);

        if ((method.Attributes & MethodAttributes.MemberAccessMask) == MethodAttributes.Public)
        {
            publicMembers.Add($"{typeName}::{reader.GetString(method.Name)}");
        }
    }
}

foreach (var methodHandle in reader.MethodDefinitions)
{
    var method = reader.GetMethodDefinition(methodHandle);

    if (method.RelativeVirtualAddress != 0)
    {
        totalIlBytes += peReader.GetMethodBody(method.RelativeVirtualAddress).Size;
    }
}

publicMembers.Sort(StringComparer.Ordinal);

var publicSurfaceHash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(string.Join("\n", publicMembers))))[..16];

Console.WriteLine($"types={reader.TypeDefinitions.Count} methods={reader.MethodDefinitions.Count} il_bytes={totalIlBytes} public_members={publicMembers.Count} public_surface={publicSurfaceHash}");
