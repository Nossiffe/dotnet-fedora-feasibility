using System.Reflection;
using System.Reflection.Metadata;

/// <summary>
/// Lists the public API of an assembly, one line per type, method and field visible outside the assembly
/// (public or protected, nested types included), with full signatures.
/// Properties and events are covered by their accessor methods (get_, set_, add_, remove_).
/// Not covered: custom attributes, parameter names, default values, constant values.
/// </summary>
internal sealed class PublicApiReader
{
    private readonly MetadataReader _metadataReader;
    private readonly SignatureTypeNameProvider _typeNames = new();

    public PublicApiReader(MetadataReader metadataReader)
    {
        _metadataReader = metadataReader;
    }

    public List<string> ReadApiLines()
    {
        var apiLines = new List<string>();

        foreach (var typeHandle in _metadataReader.TypeDefinitions)
        {
            var type = _metadataReader.GetTypeDefinition(typeHandle);

            if (!IsVisibleOutsideAssembly(type))
            {
                continue;
            }

            var typeName = _typeNames.GetTypeFromDefinition(_metadataReader, typeHandle, 0);

            apiLines.Add(DescribeType(type, typeName));
            AddVisibleMethods(type, typeName, apiLines);
            AddVisibleFields(type, typeName, apiLines);
        }

        apiLines.Sort(StringComparer.Ordinal);

        return apiLines;
    }

    private bool IsVisibleOutsideAssembly(TypeDefinition type)
    {
        var visibility = type.Attributes & TypeAttributes.VisibilityMask;

        if (visibility == TypeAttributes.Public)
        {
            return true;
        }

        var isNestedAndVisible = visibility is TypeAttributes.NestedPublic or TypeAttributes.NestedFamily or TypeAttributes.NestedFamORAssem;

        if (!isNestedAndVisible)
        {
            return false;
        }

        var declaringType = _metadataReader.GetTypeDefinition(type.GetDeclaringType());

        return IsVisibleOutsideAssembly(declaringType);
    }

    private string DescribeType(TypeDefinition type, string typeName)
    {
        var visibility = (type.Attributes & TypeAttributes.VisibilityMask) switch
        {
            TypeAttributes.NestedFamily => "protected",
            TypeAttributes.NestedFamORAssem => "protected internal",
            _ => "public",
        };

        var kind = (type.Attributes & TypeAttributes.Interface) != 0 ? "interface" : "class";
        var modifiers = new List<string>();

        if ((type.Attributes & TypeAttributes.Abstract) != 0)
        {
            modifiers.Add("abstract");
        }

        if ((type.Attributes & TypeAttributes.Sealed) != 0)
        {
            modifiers.Add("sealed");
        }

        var baseTypes = new List<string>();

        if (!type.BaseType.IsNil)
        {
            baseTypes.Add(_typeNames.GetTypeName(_metadataReader, type.BaseType));
        }

        var interfaces = type.GetInterfaceImplementations()
            .Select(handle => _typeNames.GetTypeName(_metadataReader, _metadataReader.GetInterfaceImplementation(handle).Interface))
            .Order(StringComparer.Ordinal);

        baseTypes.AddRange(interfaces);

        return $"type {visibility} {kind} {typeName} : {string.Join(", ", baseTypes)} [{string.Join(" ", modifiers)}]";
    }

    private void AddVisibleMethods(TypeDefinition type, string typeName, List<string> apiLines)
    {
        foreach (var methodHandle in type.GetMethods())
        {
            var method = _metadataReader.GetMethodDefinition(methodHandle);
            var access = MemberAccess(method.Attributes & MethodAttributes.MemberAccessMask);

            if (access == null)
            {
                continue;
            }

            var signature = method.DecodeSignature(_typeNames, null);
            var name = _metadataReader.GetString(method.Name);
            var genericArity = signature.GenericParameterCount > 0 ? $"`{signature.GenericParameterCount}" : "";
            var modifiers = new List<string>();

            if ((method.Attributes & MethodAttributes.Static) != 0)
            {
                modifiers.Add("static");
            }

            if ((method.Attributes & MethodAttributes.Abstract) != 0)
            {
                modifiers.Add("abstract");
            }

            if ((method.Attributes & MethodAttributes.Virtual) != 0)
            {
                modifiers.Add("virtual");
            }

            var parameters = string.Join(",", signature.ParameterTypes);

            apiLines.Add($"method {access} {typeName}::{name}{genericArity}({parameters}) : {signature.ReturnType} [{string.Join(" ", modifiers)}]");
        }
    }

    private void AddVisibleFields(TypeDefinition type, string typeName, List<string> apiLines)
    {
        foreach (var fieldHandle in type.GetFields())
        {
            var field = _metadataReader.GetFieldDefinition(fieldHandle);
            var access = MemberAccess((MethodAttributes)(field.Attributes & FieldAttributes.FieldAccessMask));

            if (access == null)
            {
                continue;
            }

            var fieldType = field.DecodeSignature(_typeNames, null);
            var name = _metadataReader.GetString(field.Name);
            var modifiers = new List<string>();

            if ((field.Attributes & FieldAttributes.Static) != 0)
            {
                modifiers.Add("static");
            }

            if ((field.Attributes & FieldAttributes.Literal) != 0)
            {
                modifiers.Add("const");
            }

            if ((field.Attributes & FieldAttributes.InitOnly) != 0)
            {
                modifiers.Add("readonly");
            }

            apiLines.Add($"field {access} {typeName}::{name} : {fieldType} [{string.Join(" ", modifiers)}]");
        }
    }

    /// <summary>The access of a member seen from outside the assembly, or null when it cannot be seen.</summary>
    /// <remarks>Fields and methods use the same values for their access (FieldAccessMask = MemberAccessMask).</remarks>
    private static string? MemberAccess(MethodAttributes access)
    {
        return access switch
        {
            MethodAttributes.Public => "public",
            MethodAttributes.Family => "protected",
            MethodAttributes.FamORAssem => "protected internal",
            _ => null,
        };
    }
}
