# RPM spec for Veyak (RHEL/Fedora/CentOS). Built from the Flutter Linux
# release bundle produced by `flutter build linux --release`.
# Prebuilt stripped binaries: no debuginfo to extract (and a debuginfo
# subpackage would make the CI's wildcard copy ambiguous).
%global debug_package %{nil}
Name:           veyak
Version:        %{getenv:VEYAK_VERSION}
Release:        1%{?dist}
Summary:        Native multi-protocol API studio
License:        Proprietary
URL:            https://github.com/iamdhakrey/veyak
BuildArch:      x86_64

%description
Blazing-fast, offline-first API studio for HTTP, WebSocket, GraphQL and
gRPC — built with Flutter & Rust.

%prep
# Bundle is staged into %{_sourcedir}/bundle by the CI job.

%build
# Nothing to compile — the Flutter bundle is prebuilt.

%install
mkdir -p %{buildroot}/usr/lib/veyak
mkdir -p %{buildroot}/usr/bin
mkdir -p %{buildroot}/usr/share/applications
mkdir -p %{buildroot}/usr/share/icons/hicolor/256x256/apps

cp -r %{_sourcedir}/bundle/* %{buildroot}/usr/lib/veyak/
ln -s ../lib/veyak/veyak %{buildroot}/usr/bin/veyak
cp %{_sourcedir}/com.iamdhakrey.veyak.desktop %{buildroot}/usr/share/applications/com.iamdhakrey.veyak.desktop
cp %{_sourcedir}/icon.png %{buildroot}/usr/share/icons/hicolor/256x256/apps/veyak.png

%files
/usr/lib/veyak
/usr/bin/veyak
/usr/share/applications/com.iamdhakrey.veyak.desktop
/usr/share/icons/hicolor/256x256/apps/veyak.png

%changelog
