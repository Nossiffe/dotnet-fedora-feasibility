// Prints the identity of an assembly: name, version, public key token, MVID, target framework,
// file and informational versions, AssemblyMetadata attributes, and the assemblies it references.
//
// Usage: AssemblyIdentity <assembly.dll>

using System.Reflection.Metadata;
using System.Reflection.PortableExecutable;

using var stream = File.OpenRead(args[0]);
using var peReader = new PEReader(stream);

var metadataReader = peReader.GetMetadataReader();
var assemblyName = metadataReader.GetAssemblyDefinition().GetAssemblyName();

Console.WriteLine($"name={assemblyName.Name} version={assemblyName.Version} token={FormatToken(assemblyName.GetPublicKeyToken())}");
Console.WriteLine($"metadata_version={metadataReader.MetadataVersion}");
Console.WriteLine($"mvid={metadataReader.GetGuid(metadataReader.GetModuleDefinition().Mvid)}");

foreach (var attributeHandle in metadataReader.GetAssemblyDefinition().GetCustomAttributes())
{
    var attribute = metadataReader.GetCustomAttribute(attributeHandle);
    var typeName = GetAttributeTypeName(metadataReader, attribute);

    if (typeName is "TargetFrameworkAttribute" or "AssemblyFileVersionAttribute" or "AssemblyInformationalVersionAttribute")
    {
        var value = metadataReader.GetBlobReader(attribute.Value);
        value.ReadUInt16();
        Console.WriteLine($"{typeName}={value.ReadSerializedString()}");
    }

    if (typeName == "AssemblyMetadataAttribute")
    {
        var value = metadataReader.GetBlobReader(attribute.Value);
        value.ReadUInt16();
        var key = value.ReadSerializedString();
        var keyValue = value.ReadSerializedString();
        Console.WriteLine($"AssemblyMetadataAttribute={key}:{keyValue}");
    }
}

foreach (var referenceHandle in metadataReader.AssemblyReferences)
{
    var reference = metadataReader.GetAssemblyReference(referenceHandle);
    var keyOrToken = metadataReader.GetBlobBytes(reference.PublicKeyOrToken);
    var label = keyOrToken.Length > 8 ? "public_key" : "token";
    Console.WriteLine($"reference {metadataReader.GetString(reference.Name)} {reference.Version} {label}={FormatToken(keyOrToken)}");
}

static string FormatToken(byte[]? token)
{
    if (token == null || token.Length == 0)
    {
        return "null";
    }

    return Convert.ToHexString(token).ToLowerInvariant();
}

static string GetAttributeTypeName(MetadataReader metadataReader, CustomAttribute attribute)
{
    if (attribute.Constructor.Kind == HandleKind.MemberReference)
    {
        var member = metadataReader.GetMemberReference((MemberReferenceHandle)attribute.Constructor);

        if (member.Parent.Kind == HandleKind.TypeReference)
        {
            return metadataReader.GetString(metadataReader.GetTypeReference((TypeReferenceHandle)member.Parent).Name);
        }
    }

    if (attribute.Constructor.Kind == HandleKind.MethodDefinition)
    {
        var method = metadataReader.GetMethodDefinition((MethodDefinitionHandle)attribute.Constructor);
        return metadataReader.GetString(metadataReader.GetTypeDefinition(method.GetDeclaringType()).Name);
    }

    return "";
}
