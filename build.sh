#!/usr/bin/env bash
# Build script for the GUI application with toggle-server feature
# Dependencies: libgtk-3-dev, libnotify-bin
# Compile the main.bas file with FreeBASIC compiler
# Add libraries as needed in the freeBASIC way ( -l gtk3 etc...)

# fbc -exx -g -s gui main.bas -d __USE_GTK3__ -x toggle-server -l gtk-3 -mt
# -g debugging symbols
# -exx adds error checking with Resume support, array bounds and null-pointer checking (including the 
# procedure pointers), plus stack overflow checking with gas64 backend.
#fbc -exx -g -s gui main.bas -d __USE_GTK3__ -x toggle-server -l gtk-3 -mt
fbc -exx -g -s gui main.bas -x toggle-server -l gtk-3 -mt
if [ $? -gt 0 ]; then
	echo -e "\033[31;47mERROR: build failed\033[0m"
	exit 1
fi
echo "Build succeeded"
echo ''
# PACKAGE BUILDING
echo "Creating Debian package..."

# Read version from source
VERSION=$(sed 's/.*= *//' version.bi | sed 's/\(.*\)\(.\)$/\1.\2/')

# 1. Create directory structure
PKG_DIR="deb-$VERSION"
rm -rf $PKG_DIR
mkdir -p $PKG_DIR/DEBIAN
mkdir -p $PKG_DIR/usr/local/bin
mkdir -p $PKG_DIR/usr/share/applications
mkdir -p $PKG_DIR/usr/share/icons/hicolor/scalable/apps
mkdir -p $PKG_DIR/usr/docs/toggle-server

# 2. Create Control File
cat > $PKG_DIR/DEBIAN/control <<EOF
Package: toggle-server
Version: ${VERSION}
Architecture: amd64
Maintainer: Eric Sebasta <allpraise@gma1l.com>
Section: devel
Priority: optional
Depends: libnotify-bin, pkexec | policykit-1, libgtk-3-0
Description: Toggle LAMP Server GUI
 A GUI tool to toggle Apache and MySQL services. Includes
 a bit of editing power and tools as well.
 Source in /usr/docs/toggle-server
EOF

# 3. Create Desktop Entry
cat > $PKG_DIR/usr/share/applications/toggle-server.desktop <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Toggle Server
Comment=Toggle LAMP Stack
Exec=/usr/local/bin/toggle-server
Icon=toggle-lamp
Terminal=false
Categories=Development;
EOF

# 4. Copy Files
cp toggle-server $PKG_DIR/usr/local/bin/
cp toggle-lamp.svg $PKG_DIR/usr/share/icons/hicolor/scalable/apps/
cp *.bas $PKG_DIR/usr/docs/toggle-server/
cp *.bi $PKG_DIR/usr/docs/toggle-server/
cp build.sh $PKG_DIR/usr/docs/toggle-server/
cp LICENSE $PKG_DIR/usr/docs/toggle-server/
cp README.md $PKG_DIR/usr/docs/toggle-server/
# 5. Build Package
dpkg-deb --root-owner-group --build $PKG_DIR "toggle-server_${VERSION}_amd64.deb"
if [ $? -gt 0 ]; then
	echo -e "\033[31;47mERROR: build failed\033[0m"
	exit 1
fi
echo -e "\033[34;47mPackage built\033[0m toggle-server_${VERSION}_amd64.deb"
