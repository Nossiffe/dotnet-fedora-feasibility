using System.Collections.Immutable;
using System.Reflection.Metadata;

/// <summary>
/// Turns the types found in metadata signatures into readable names, like "System.Collections.Generic.List`1&lt;System.String&gt;".
/// Names are written without their assembly: a .NET Standard build and a .NET 10 build of the same library
/// find the same types in different assemblies (netstandard.dll, System.Runtime.dll).
/// </summary>
internal sealed class SignatureTypeNameProvider : ISignatureTypeProvider<string, object?>
{
    public string GetPrimitiveType(PrimitiveTypeCode typeCode)
    {
        return $"System.{typeCode}";
    }

    public string GetTypeFromDefinition(MetadataReader reader, TypeDefinitionHandle handle, byte rawTypeKind)
    {
        var type = reader.GetTypeDefinition(handle);
        var name = reader.GetString(type.Name);

        if (type.IsNested)
        {
            var declaringTypeName = GetTypeFromDefinition(reader, type.GetDeclaringType(), rawTypeKind);

            return $"{declaringTypeName}+{name}";
        }

        return QualifiedName(reader.GetString(type.Namespace), name);
    }

    public string GetTypeFromReference(MetadataReader reader, TypeReferenceHandle handle, byte rawTypeKind)
    {
        var type = reader.GetTypeReference(handle);
        var name = reader.GetString(type.Name);

        if (type.ResolutionScope.Kind == HandleKind.TypeReference)
        {
            var declaringTypeName = GetTypeFromReference(reader, (TypeReferenceHandle)type.ResolutionScope, rawTypeKind);

            return $"{declaringTypeName}+{name}";
        }

        return QualifiedName(reader.GetString(type.Namespace), name);
    }

    public string GetTypeFromSpecification(MetadataReader reader, object? genericContext, TypeSpecificationHandle handle, byte rawTypeKind)
    {
        return reader.GetTypeSpecification(handle).DecodeSignature(this, genericContext);
    }

    /// <summary>Names a base type or an interface, which metadata stores as a definition, a reference or a specification.</summary>
    public string GetTypeName(MetadataReader reader, EntityHandle handle)
    {
        return handle.Kind switch
        {
            HandleKind.TypeDefinition => GetTypeFromDefinition(reader, (TypeDefinitionHandle)handle, 0),
            HandleKind.TypeReference => GetTypeFromReference(reader, (TypeReferenceHandle)handle, 0),
            HandleKind.TypeSpecification => GetTypeFromSpecification(reader, null, (TypeSpecificationHandle)handle, 0),
            _ => $"<{handle.Kind}>",
        };
    }

    public string GetSZArrayType(string elementType)
    {
        return $"{elementType}[]";
    }

    public string GetArrayType(string elementType, ArrayShape shape)
    {
        var dimensionSeparators = new string(',', shape.Rank - 1);

        return $"{elementType}[{dimensionSeparators}]";
    }

    public string GetByReferenceType(string elementType)
    {
        return $"{elementType}&";
    }

    public string GetPointerType(string elementType)
    {
        return $"{elementType}*";
    }

    public string GetPinnedType(string elementType)
    {
        return $"{elementType} pinned";
    }

    public string GetGenericInstantiation(string genericType, ImmutableArray<string> typeArguments)
    {
        return $"{genericType}<{string.Join(",", typeArguments)}>";
    }

    public string GetGenericTypeParameter(object? genericContext, int index)
    {
        return $"!{index}";
    }

    public string GetGenericMethodParameter(object? genericContext, int index)
    {
        return $"!!{index}";
    }

    public string GetModifiedType(string modifier, string unmodifiedType, bool isRequired)
    {
        var modifierKind = isRequired ? "modreq" : "modopt";

        return $"{unmodifiedType} {modifierKind}({modifier})";
    }

    public string GetFunctionPointerType(MethodSignature<string> signature)
    {
        var parameterAndReturnTypes = signature.ParameterTypes.Append(signature.ReturnType);

        return $"delegate*<{string.Join(",", parameterAndReturnTypes)}>";
    }

    private static string QualifiedName(string typeNamespace, string name)
    {
        if (typeNamespace.Length == 0)
        {
            return name;
        }

        return $"{typeNamespace}.{name}";
    }
}
