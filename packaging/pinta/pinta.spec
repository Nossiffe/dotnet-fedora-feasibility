# This spec builds Pinta and the NuGet packages it uses from source, without network.
# The only NuGet packages that are not built here come from Fedora's source-built packages
# (dotnet-sdk-10.0-source-built-artifacts and dotnet-sdk-11.0-source-built-artifacts).
# Tests and logs: https://github.com/Nossiffe/dotnet-fedora-feasibility

# Pinta: a commit of master after the last release, 3.1.2 (Pinta's configure.ac already says 3.2).
# It has the commit of Pinta pull request 2417 (3801ccc8): from /usr/share/pinta, Pinta finds its
# translations in /usr/share/locale. Pinta 3.1.2 targets net8.0, with GirCore 0.7.0,
# System.CommandLine 2.0.1 and Tmds.DBus 0.22.0. This commit targets net10.0, with the versions
# that this spec builds or takes from Fedora.
%global pinta_commit 3db2e269b8a19bb184c8d66e56037a51c3698f17
%global pinta_shortcommit %{lua: print(string.sub(rpm.expand("%{pinta_commit}"), 1, 7))}
# The date of the commit.
%global pinta_date 20261212
# Fedora's Versioning guidelines: a snapshot is <last release>^<date>.<commit>.
%global pinta_last_release 3.1.2

# The commits recorded in the published NuGet packages that Pinta uses, with two exceptions:
# gir-files is the submodule commit of gir.core, and Mono.Cecil is the commit of its tag 0.10.1.
%global gircore_commit 7a4bb23b39f3fba529f137e1fec9fcf1446a2af8
%global girfiles_commit 520c994d143786b6c65e5bffdb6caa7ebcb1eac2
%global monoaddins_commit 837c3290113fde43d7bc2a9b390d533bb3a5fbed
%global cecil_commit 5e52c3ab69a3ee1e9102edfea89177cf43a65535
%global sharpziplib_commit 1b1ab013ce1df02d8f27cf582197759c614d9126
%global dbusprotocol_commit 5557e043025de2251128ab8048c9d3f0cf50495e
%global dbusgenerator_commit 408b86b59372458dd7239c5668c2c4951ce6e7cf
# Only used to build GirTool, the tool that generates GirCore's code: not shipped.
%global oneof_commit 6e02dbe75d0f20f198c640d4c04190a85c5ac9e6
%global serilog_commit 5625030e8f8fceca2e3180575aba174751ef7add
%global serilogconsole_commit b3cb1f042f5636161b831fa8816d70d865a5eec4

# Only managed assemblies: there is nothing for debuginfo.
%global debug_package %{nil}

# The package is noarch: Pinta's folder is /usr/share/pinta, not %%{_libdir}/pinta (/usr/lib64 on x86_64).
%global pinta_dir %{_datadir}/%{name}

Name:           pinta
Version:        %{pinta_last_release}^%{pinta_date}.%{pinta_shortcommit}
Release:        3%{?dist}
Summary:        Drawing and image editing program

# Pinta: MIT (license-mit.txt), and MIT for the Paint.NET 3.36 code (license-pdn.txt). The icons
# from Paint.NET are not in Source0 (pinta-generate-tarball.sh).
# Pinta's icons (readme.md, Pinta.Resources/icons/pinta-icons.md and
# Pinta.Resources/icons/hicolor/scalable/readme.md): Pinta contributors: MIT. Silk: CC-BY-2.5
# (Silk's own readme.txt; Pinta's readme says 3.0). Google Material icons: Apache-2.0. Fluent UI
# icons: MIT. GIMP icons: CC-BY-4.0. Pinta's readme also names Fugue (CC-BY-3.0), but no Fugue
# icon is left in Pinta.
# Application icon: CC-BY-SA-2.0 (the license in the metadata of its SVG file, from Tango).
# AppStream metadata: CC0-1.0.
# Bundled: GirCore, Mono.Cecil, SharpZipLib, Tmds.DBus.Protocol, System.CommandLine: MIT.
# Bundled: Mono.Addins: MIT, and Apache-2.0 for Mono.Addins.Setup/WebRequestHelper.cs.
# Bundled: Clipper (ParagonClipper): BSL-1.0.
# GirCore's code is generated from GIR files (LGPL-2.1, only used during the build): the DLLs have
# the names and signatures of the GObject libraries, not the text of their documentation.
License:        MIT AND Apache-2.0 AND BSL-1.0 AND CC-BY-2.5 AND CC-BY-4.0 AND CC-BY-SA-2.0 AND CC0-1.0
URL:            https://www.pinta-project.com/

# Pinta's archive without the 33 icons that come from Paint.NET (CC-BY-NC-ND-2.5, not allowed in
# Fedora, even in a source package). Made from
# https://github.com/PintaProject/Pinta/archive/%%{pinta_commit}/Pinta-%%{pinta_commit}.tar.gz with:
# ./pinta-generate-tarball.sh %%{pinta_commit}
Source0:        Pinta-%{pinta_commit}-clean.tar.gz
Source1:        https://github.com/gircore/gir.core/archive/%{gircore_commit}/gir.core-%{gircore_commit}.tar.gz
Source2:        https://github.com/Gir-Core/gir-files/archive/%{girfiles_commit}/gir-files-%{girfiles_commit}.tar.gz
Source3:        https://github.com/mono/mono-addins/archive/%{monoaddins_commit}/mono-addins-%{monoaddins_commit}.tar.gz
Source4:        https://github.com/jbevain/cecil/archive/%{cecil_commit}/cecil-%{cecil_commit}.tar.gz
Source5:        https://github.com/icsharpcode/SharpZipLib/archive/%{sharpziplib_commit}/SharpZipLib-%{sharpziplib_commit}.tar.gz
# ParagonClipper's package has a netstandard2.0 Clipper.dll with the same public API as clipper.cs
# of Clipper 6.4.2 (feasibility tests, step 2).
Source6:        https://downloads.sourceforge.net/polyclipping/clipper_ver6.4.2.zip
Source7:        https://github.com/tmds/Tmds.DBus/archive/%{dbusprotocol_commit}/Tmds.DBus-%{dbusprotocol_commit}.tar.gz
Source8:        https://github.com/tmds/Tmds.DBus/archive/%{dbusgenerator_commit}/Tmds.DBus-%{dbusgenerator_commit}.tar.gz
Source9:        https://github.com/mcintyre321/OneOf/archive/%{oneof_commit}/OneOf-%{oneof_commit}.tar.gz
Source10:       https://github.com/serilog/serilog/archive/%{serilog_commit}/serilog-%{serilog_commit}.tar.gz
Source11:       https://github.com/serilog/serilog-sinks-console/archive/%{serilogconsole_commit}/serilog-sinks-console-%{serilogconsole_commit}.tar.gz
# Builds the NuGet packages above, in order, into a local package source.
Source100:      build-dependencies.sh
# The Clipper archive only has an old .NET Framework project.
Source101:      Clipper.csproj
Source102:      pinta-generate-tarball.sh
# System.CommandLine's NuGet package has no license file. Its license, unchanged since 2019:
# https://github.com/dotnet/command-line-api/blob/64c271e7aef814426eb4953cbc849befa8dfed4f/LICENSE.md
Source103:      System.CommandLine-LICENSE.md

# The patches are Fedora-specific and not sent upstream: they only remove or replace NuGet
# packages that Fedora does not ship, for a build that only has Fedora's packages.
# Mono.Addins: PackageReferences that net10.0 does not need, and Microsoft.SourceLink.GitHub.
Patch1:         mono-addins-net10-references.patch
# SharpZipLib: Microsoft.SourceLink.GitHub (the .NET SDK includes Source Link since .NET 8).
Patch2:         sharpziplib-sourcelink.patch
# Tmds.DBus.Generator: Microsoft.CodeAnalysis.Analyzers 3.11.0, which only checks its own code.
Patch3:         tmds-dbus-generator-analyzers.patch
# OneOf: Microsoft.SourceLink.GitHub.
Patch4:         oneof-sourcelink.patch
# Serilog: PolySharp, polyfills for old target frameworks.
Patch5:         serilog-polysharp.patch
# Serilog.Sinks.Console: Nullable, attributes for old target frameworks.
Patch6:         serilog-sinks-console-nullable.patch
# GirTool: StrongInject, replaced with plain code that creates the same objects.
Patch7:         girtool-replace-stronginject.patch
# GirTool: from System.CommandLine 2.0.0-beta4 to 2.0.15, the 2.0 version in Fedora's packages.
Patch8:         girtool-system-commandline-2.0.patch

# Like Pinta's own install: .NET assemblies and a shell script, no apphost.
BuildArch:      noarch
# The architectures that .NET runs on (%%{dotnet_arches} comes from redhat-rpm-config).
ExclusiveArch:  %{dotnet_arches} noarch

# Pinta targets net10.0. GirTool targets net11.0.
BuildRequires:  dotnet-sdk-10.0
BuildRequires:  dotnet-sdk-11.0
BuildRequires:  dotnet-sdk-10.0-source-built-artifacts
BuildRequires:  dotnet-sdk-11.0-source-built-artifacts
# Pinta's autotools build (autogen.sh, configure.ac).
BuildRequires:  autoconf
BuildRequires:  autoconf-archive
BuildRequires:  automake
BuildRequires:  gettext
BuildRequires:  glib2-devel
BuildRequires:  intltool
BuildRequires:  make
BuildRequires:  pkgconfig(gtk4) >= 4.18
BuildRequires:  pkgconfig(libadwaita-1) >= 1.8
BuildRequires:  unzip
BuildRequires:  desktop-file-utils
BuildRequires:  libappstream-glib

Requires:       dotnet-runtime-10.0
# Pinta uses GTK 4 and libadwaita through GirCore. The versions come from Pinta's configure.ac.
Requires:       gtk4 >= 4.18
Requires:       libadwaita >= 1.8
# The icons go into folders that hicolor-icon-theme owns.
Requires:       hicolor-icon-theme

# Pinta gets these libraries as NuGet packages, and ships their DLLs in its folder.
# System.CommandLine 3.0.0 comes from Fedora's source-built packages. This spec builds the others
# from their sources (Source1 to Source8) into a local NuGet feed. The packaging guidelines have
# no section on .NET libraries yet: https://forge.fedoraproject.org/packaging/guidelines/issues/1193
Provides:       bundled(nuget-GirCore.Adw-1) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.Cairo-1.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.FreeType2-2.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.Gdk-4.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.GdkPixbuf-2.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.Gio-2.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.GLib-2.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.GObject-2.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.Graphene-1.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.Gsk-4.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.Gtk-4.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.HarfBuzz-0.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.Pango-1.0) = 0.9.0~preview.2
Provides:       bundled(nuget-GirCore.PangoCairo-1.0) = 0.9.0~preview.2
Provides:       bundled(nuget-Mono.Addins) = 1.4.2~alpha.4
Provides:       bundled(nuget-Mono.Addins.CecilReflector) = 1.4.2~alpha.4
Provides:       bundled(nuget-Mono.Addins.Setup) = 1.4.2~alpha.4
Provides:       bundled(nuget-Mono.Cecil) = 0.10.1
Provides:       bundled(nuget-ParagonClipper) = 6.4.2
Provides:       bundled(nuget-SharpZipLib) = 1.3.3
Provides:       bundled(nuget-System.CommandLine) = 3.0.0
Provides:       bundled(nuget-Tmds.DBus.Protocol) = 0.95.2

%description
Pinta is a drawing and image editing program. It has layers, unlimited undo,
more than 35 effects and adjustments, and drawing tools: brushes, shapes,
text, gradients, selections and more.


%prep
%setup -q -c -n %{name}-%{version}-build -a 1 -a 2 -a 3 -a 4 -a 5 -a 7 -a 8 -a 9 -a 10 -a 11

# Short folder names, used by build-dependencies.sh.
mv Pinta-%{pinta_commit} Pinta
mv gir.core-%{gircore_commit} gir.core
rm -rf gir.core/ext/gir-files
mv gir-files-%{girfiles_commit} gir.core/ext/gir-files
mv mono-addins-%{monoaddins_commit} mono-addins
mv cecil-%{cecil_commit} cecil
mv SharpZipLib-%{sharpziplib_commit} SharpZipLib
mv Tmds.DBus-%{dbusprotocol_commit} tmds-dbus-protocol
mv Tmds.DBus-%{dbusgenerator_commit} tmds-dbus-generator
mv OneOf-%{oneof_commit} OneOf
mv serilog-%{serilog_commit} serilog
mv serilog-sinks-console-%{serilogconsole_commit} serilog-sinks-console

# The 33 PNG icons that pinta-generate-tarball.sh removes are the same images as icons of
# Paint.NET 3.36, whose license puts its PNG files under CC-BY-NC-ND-2.5. 27 of them are also in
# Paint.NET 3.0, whose license is less clear: they are removed too. Stop if Source0 still has one.
for icon in $(bash %{SOURCE102} --list)
do
    if [ -e Pinta/Pinta.Resources/icons/hicolor/16x16/actions/${icon}.png ]; then
        echo "${icon}.png comes from Paint.NET: make Source0 with pinta-generate-tarball.sh" >&2
        exit 1
    fi
done

# No prebuilt binaries in the build (Packaging Guidelines). Mono.Cecil's tests have prebuilt
# assemblies and symbol files, and serilog-sinks-console has a .DS_Store file. The build uses
# neither: Mono.Cecil.csproj only compiles the folders of the library.
rm -r cecil/Test cecil/rocks/Test cecil/symbols/mdb/Test cecil/symbols/pdb/Test
rm serilog-sinks-console/.github/.DS_Store
prebuilt_files="$(find . -type f \( -iname '*.dll' -o -iname '*.exe' -o -iname '*.so' -o -iname '*.jar' \
    -o -iname '*.pdb' -o -iname '*.mdb' -o -iname '*.nupkg' -o -iname '.DS_Store' \))"
if [ -n "$prebuilt_files" ]; then
    echo "Prebuilt files in the sources: remove them in %%prep" >&2
    echo "$prebuilt_files" >&2
    exit 1
fi

# Only clipper.cs and the license: the archive also has prebuilt binaries.
mkdir clipper
unzip -q -j %{SOURCE6} 'C#/clipper_library/clipper.cs' License.txt -d clipper
cp -p %{SOURCE101} clipper/Clipper.csproj
install -m 0755 %{SOURCE100} build-dependencies.sh

# mono-addins pins the .NET 5 SDK.
rm mono-addins/global.json

%patch -P 1 -p1 -d mono-addins
%patch -P 2 -p1 -d SharpZipLib
%patch -P 3 -p1 -d tmds-dbus-generator
%patch -P 4 -p1 -d OneOf
%patch -P 5 -p1 -d serilog
%patch -P 6 -p1 -d serilog-sinks-console
%patch -P 7 -p1 -d gir.core
%patch -P 8 -p1 -d gir.core

# The licenses of the bundled libraries.
mkdir licenses
cp -p gir.core/license.txt licenses/GirCore-license.txt
cp -p mono-addins/COPYING licenses/Mono.Addins-COPYING
cp -p cecil/LICENSE.txt licenses/Mono.Cecil-LICENSE.txt
cp -p SharpZipLib/LICENSE.txt licenses/SharpZipLib-LICENSE.txt
cp -p clipper/License.txt licenses/Clipper-License.txt
cp -p tmds-dbus-protocol/COPYING licenses/Tmds.DBus-COPYING
cp -p %{SOURCE103} licenses/System.CommandLine-LICENSE.md
# The text of Apache-2.0: WebRequestHelper.cs and the readme of the SVG icons only name it.
# Serilog's LICENSE file is this text.
cp -p serilog/LICENSE licenses/Apache-2.0.txt

# Pinta uses the .NET 10 SDK. dotnet reads global.json from the current folder: Pinta's Makefile
# runs dotnet from this folder.
cat > Pinta/global.json <<'EOF'
{
  "sdk": {
    "version": "10.0.100",
    "rollForward": "latestFeature"
  }
}
EOF

# Pinta's only package sources: Fedora's source-built packages and the packages built in %%build.
cat > nuget.config <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <packageSources>
    <clear />
    <add key="fedora-source-built" value="feeds/fedora" />
    <add key="built-from-source" value="feeds/rebuilt" />
  </packageSources>
</configuration>
EOF


%build
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
# No build servers: they would outlive the build.
export DOTNET_CLI_USE_MSBUILD_SERVER=0 MSBUILDDISABLENODEREUSE=1 UseSharedCompilation=false
export NUGET_PACKAGES="$PWD/nuget-packages"

# Fedora's source-built NuGet packages, in one flat folder with lower-case names.
mkdir -p feeds/fedora-archives feeds/fedora
for archive in $(rpm -ql dotnet-sdk-10.0-source-built-artifacts dotnet-sdk-11.0-source-built-artifacts | grep '\.tar\.gz$'); do
    tar -xzf "$archive" -C feeds/fedora-archives --wildcards '*.nupkg'
done
find feeds/fedora-archives -name '*.nupkg' | while read -r package; do
    ln -sf "$PWD/$package" "feeds/fedora/$(basename "${package,,}")"
done

./build-dependencies.sh feeds/fedora feeds/rebuilt

pushd Pinta
intltoolize --copy --force --automake
autoreconf --force --install
# Pinta's install puts its assemblies in $libdir/pinta: --libdir=%%{_datadir} puts them in
# %%{pinta_dir}. The last --libdir wins: it replaces the %%{_libdir} that %%configure passes.
%configure --libdir=%{_datadir}
popd
%make_build -C Pinta


%install
%make_install -C Pinta
# For add-in developers: not needed to run Pinta.
rm %{buildroot}%{_datadir}/pkgconfig/pinta.pc
# rpmlint: the DLLs that come from the NuGet packages are installed with mode 744.
find %{buildroot}%{pinta_dir} -name '*.dll' -exec chmod 0644 {} +
%find_lang %{name}


%check
# Pinta's unit tests (tests/Pinta.Core.Tests and tests/Pinta.Effects.Tests) are not run: they use
# NUnit, NUnit3TestAdapter and Microsoft.NET.Test.Sdk, which this spec does not build.
desktop-file-validate %{buildroot}%{_datadir}/applications/com.github.PintaProject.Pinta.desktop
appstream-util validate-relax --nonet %{buildroot}%{_metainfodir}/com.github.PintaProject.Pinta.metainfo.xml
# Pinta reads its command line before it starts GTK: --version needs no display.
dotnet %{buildroot}%{pinta_dir}/Pinta.dll --version


%files -f %{name}.lang
%license Pinta/license-mit.txt Pinta/license-pdn.txt licenses/*
%doc Pinta/readme.md Pinta/CHANGELOG.md
%{_bindir}/%{name}
%{pinta_dir}/
%{_datadir}/applications/com.github.PintaProject.Pinta.desktop
%{_metainfodir}/com.github.PintaProject.Pinta.metainfo.xml
%{_datadir}/icons/hicolor/*/*/*
%{_mandir}/man1/%{name}.1*


%changelog
* Tue Dec 15 2026 Pierre-Eric Tessa <28632064+Nossiffe@users.noreply.github.com> - 3.1.2^20261212.3db2e26-3
- Comment where the bundled NuGet packages come from
- Rewrite the first comment of the spec for the package review

* Sat Dec 12 2026 Pierre-Eric Tessa <28632064+Nossiffe@users.noreply.github.com> - 3.1.2^20261212.3db2e26-2
- Remove the prebuilt test assemblies of Mono.Cecil and a .DS_Store file in %%prep, and stop
  if a prebuilt file is left
- Comment the upstream status of each patch, why Pinta is a snapshot, and why %%check does not
  run Pinta's unit tests

* Sat Dec 12 2026 Pierre-Eric Tessa <28632064+Nossiffe@users.noreply.github.com> - 3.1.2^20261212.3db2e26-1
- Update to Pinta commit 3db2e26, which has the commit of Pinta pull request 2417
- Version: a snapshot after the last release of Pinta, 3.1.2 (Fedora's Versioning guidelines)
- Install the assemblies in /usr/share/pinta

* Thu Dec 10 2026 Pierre-Eric Tessa <28632064+Nossiffe@users.noreply.github.com> - 3.2~20261201git4152e12-6
- Use an archive of Pinta without the 33 icons from Paint.NET (pinta-generate-tarball.sh)
- License: remove CC-BY-3.0 (no Fugue icon is left), add CC-BY-SA-2.0 (application icon)
  and CC0-1.0 (AppStream metadata)
- Ship the texts of Apache-2.0 and of System.CommandLine's license

* Thu Dec 10 2026 Pierre-Eric Tessa <28632064+Nossiffe@users.noreply.github.com> - 3.2~20261201git4152e12-4
- Remove the 33 icons that come from Paint.NET (CC-BY-NC-ND-2.5)
- Add CC-BY-2.5 to License, for the Silk icons

* Wed Dec 09 2026 Pierre-Eric Tessa <28632064+Nossiffe@users.noreply.github.com> - 3.2~20261201git4152e12-3
- Build as noarch, like Pinta's own install: .NET assemblies and a shell script, no apphost
- Install the assemblies in /usr/lib/pinta

* Wed Dec 09 2026 Pierre-Eric Tessa <28632064+Nossiffe@users.noreply.github.com> - 3.2~20261201git4152e12-2
- Install the DLLs with mode 644
- Require hicolor-icon-theme for the icon folders
- Add Apache-2.0 and CC-BY-4.0 to the License tag

* Tue Dec 08 2026 Pierre-Eric Tessa <28632064+Nossiffe@users.noreply.github.com> - 3.2~20261201git4152e12-1
- Feasibility build: Pinta and its NuGet packages from source, with Fedora's packages only
