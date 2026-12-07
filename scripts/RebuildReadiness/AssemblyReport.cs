namespace RebuildReadiness;

public sealed record AssemblyReport(
    string PackageId,
    string PackageVersion,
    string AssemblyPath,
    bool IsDeterministic,
    string PdbSource,
    bool HasSourceLink,
    bool HasCompilationOptions,
    bool HasMetadataReferences)
{
    public string Readiness
    {
        get
        {
            if (PdbSource == "none")
            {
                return "no-pdb";
            }

            if (HasSourceLink && HasCompilationOptions && HasMetadataReferences)
            {
                return "rebuild-ready";
            }

            if (HasSourceLink)
            {
                return "source-located";
            }

            return "pdb-only";
        }
    }
}
