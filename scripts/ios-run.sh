#!/usr/bin/env bash
# Cargo runner for aarch64-apple-ios (see .cargo/config.toml). Cargo calls it with the path of
# the built binary; it wraps the binary in an .app, signs it, installs it on the paired iPhone
# and launches it, with the app's output shown here.
#
# One-time setup: sign in to Xcode (Settings > Accounts) and create an "Apple Development"
# certificate there (Manage Certificates > +). The provisioning profile is created and renewed
# automatically through a throwaway Xcode project in target/.
#
# Overrides: IOS_DEVICE=<udid> picks the phone, TEAM_ID=<id> picks the signing team.
set -euo pipefail

BUNDLE_ID="com.brekbrekker.game"
APP_NAME="Brek Brekker"
MIN_IOS="15.0"
# iOS 27 kills apps built with the iOS 27 SDK that don't use Apple's scene-based startup
# (UIScene), which winit, Bevy's windowing library, doesn't support yet. Marking the binary as
# built with this older SDK skips that check. Dev-only workaround: App Store builds will need
# winit/Bevy support for UIScene.
SDK_OVERRIDE="26.0"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$1"
shift
EXE="$(basename "$BIN")"
OUT="$(cd "$(dirname "$BIN")" && pwd)"
APP="$OUT/$EXE.app"
WORK="$OUT/ios-run"
PROFILE_DIRS=(
  "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
  "$HOME/Library/MobileDevice/Provisioning Profiles"
)
mkdir -p "$WORK"

die() { echo "ios-run: $*" >&2; exit 1; }
step() { echo "ios-run: $*" >&2; }

# --- Device ----------------------------------------------------------------------------------

# Prints the UDID of the first paired physical iPhone.
find_device() {
  local json="$WORK/devices.json" i=0 udid platform reality
  xcrun devicectl list devices --quiet --json-output "$json" >/dev/null 2>&1 || return 1
  while udid=$(plutil -extract "result.devices.$i.hardwareProperties.udid" raw -o - "$json" 2>/dev/null); do
    platform=$(plutil -extract "result.devices.$i.hardwareProperties.platform" raw -o - "$json" 2>/dev/null || true)
    reality=$(plutil -extract "result.devices.$i.hardwareProperties.reality" raw -o - "$json" 2>/dev/null || true)
    if [[ $platform == iOS && $reality == physical ]]; then
      echo "$udid"
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

# --- Signing ---------------------------------------------------------------------------------

# Prints the team ID (the certificate's OU) of the first Apple Development certificate.
find_team() {
  security find-certificate -a -c "Apple Development" -p 2>/dev/null \
    | openssl x509 -noout -subject 2>/dev/null \
    | sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*/\1/p' \
    | head -1
}

# Prints the path of the longest-valid provisioning profile for TEAM.BUNDLE_ID that includes
# DEVICE. Leaves the decoded profile in $WORK/profile.plist.
find_profile() {
  local now best="" best_exp="" dir f plist="$WORK/candidate.plist" appid exp
  now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  for dir in "${PROFILE_DIRS[@]}"; do
    [[ -d $dir ]] || continue
    for f in "$dir"/*.mobileprovision; do
      [[ -e $f ]] || continue
      security cms -D -i "$f" >"$plist" 2>/dev/null || continue
      appid=$(plutil -extract Entitlements.application-identifier raw -o - "$plist" 2>/dev/null) || continue
      [[ $appid == "$TEAM.$BUNDLE_ID" ]] || continue
      exp=$(plutil -extract ExpirationDate raw -o - "$plist" 2>/dev/null) || continue
      [[ $exp > $now ]] || continue
      plutil -extract ProvisionedDevices json -o - "$plist" 2>/dev/null | grep -q "$DEVICE" || continue
      if [[ -z $best || $exp > $best_exp ]]; then
        best="$f"
        best_exp="$exp"
        cp "$plist" "$WORK/profile.plist"
      fi
    done
  done
  [[ -n $best ]] && echo "$best"
}

# Builds a throwaway Xcode project with our bundle ID so that Xcode registers the phone and
# creates (or renews) the development certificate and provisioning profile.
provision() {
  local proj="$WORK/Provisioning"
  rm -rf "$proj"
  mkdir -p "$proj/Stub.xcodeproj/xcshareddata/xcschemes"
  echo 'int main(void) { return 0; }' >"$proj/main.c"
  cat >"$proj/Stub.xcodeproj/project.pbxproj" <<EOF
// !\$*UTF8*\$!
{
	archiveVersion = 1;
	classes = {
	};
	objectVersion = 56;
	objects = {
		A10000000000000000000006 = {isa = PBXBuildFile; fileRef = A10000000000000000000004; };
		A10000000000000000000004 = {isa = PBXFileReference; lastKnownFileType = sourcecode.c.c; path = main.c; sourceTree = "<group>"; };
		A10000000000000000000005 = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Stub.app; sourceTree = BUILT_PRODUCTS_DIR; };
		A1000000000000000000000D = {isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
		A10000000000000000000002 = {isa = PBXGroup; children = (A10000000000000000000004, A10000000000000000000003, ); sourceTree = "<group>"; };
		A10000000000000000000003 = {isa = PBXGroup; children = (A10000000000000000000005, ); name = Products; sourceTree = "<group>"; };
		A10000000000000000000008 = {isa = PBXNativeTarget; buildConfigurationList = A1000000000000000000000B; buildPhases = (A10000000000000000000007, A1000000000000000000000D, ); buildRules = (); dependencies = (); name = Stub; productName = Stub; productReference = A10000000000000000000005; productType = "com.apple.product-type.application"; };
		A10000000000000000000001 = {isa = PBXProject; attributes = {LastUpgradeCheck = 2700; TargetAttributes = {A10000000000000000000008 = {DevelopmentTeam = $TEAM; ProvisioningStyle = Automatic; }; }; }; buildConfigurationList = A10000000000000000000009; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, Base, ); mainGroup = A10000000000000000000002; productRefGroup = A10000000000000000000003; projectDirPath = ""; projectRoot = ""; targets = (A10000000000000000000008, ); };
		A10000000000000000000007 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (A10000000000000000000006, ); runOnlyForDeploymentPostprocessing = 0; };
		A1000000000000000000000A = {isa = XCBuildConfiguration; buildSettings = {SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = $MIN_IOS; }; name = Debug; };
		A1000000000000000000000C = {isa = XCBuildConfiguration; buildSettings = {CODE_SIGN_STYLE = Automatic; DEVELOPMENT_TEAM = $TEAM; GENERATE_INFOPLIST_FILE = YES; INFOPLIST_KEY_UILaunchScreen_Generation = YES; PRODUCT_BUNDLE_IDENTIFIER = "$BUNDLE_ID"; PRODUCT_NAME = Stub; SDKROOT = iphoneos; TARGETED_DEVICE_FAMILY = 1; }; name = Debug; };
		A10000000000000000000009 = {isa = XCConfigurationList; buildConfigurations = (A1000000000000000000000A, ); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; };
		A1000000000000000000000B = {isa = XCConfigurationList; buildConfigurations = (A1000000000000000000000C, ); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; };
	};
	rootObject = A10000000000000000000001;
}
EOF
  cat >"$proj/Stub.xcodeproj/xcshareddata/xcschemes/Stub.xcscheme" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "2700" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "A10000000000000000000008" BuildableName = "Stub.app" BlueprintName = "Stub" ReferencedContainer = "container:Stub.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <LaunchAction buildConfiguration = "Debug" launchStyle = "0" useCustomWorkingDirectory = "NO">
   </LaunchAction>
</Scheme>
EOF
  xcodebuild -project "$proj/Stub.xcodeproj" -scheme Stub -configuration Debug \
    -destination "id=$DEVICE" -derivedDataPath "$proj/DerivedData" \
    -allowProvisioningUpdates -allowProvisioningDeviceRegistration -quiet build >&2
}

# Prints the SHA-1 of a keychain signing identity whose certificate is in the profile.
find_identity() {
  local i=0 cert sha ids
  ids=$(security find-identity -v -p codesigning)
  while cert=$(plutil -extract "DeveloperCertificates.$i" raw -o - "$WORK/profile.plist" 2>/dev/null); do
    sha=$(echo "$cert" | base64 -D | openssl x509 -inform DER -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
    if grep -q "$sha" <<<"$ids"; then
      echo "$sha"
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

# --- Main ------------------------------------------------------------------------------------

DEVICE="${IOS_DEVICE:-}"
[[ -n $DEVICE ]] || DEVICE=$(find_device) || die "no paired iPhone found (check: xcrun devicectl list devices)"

TEAM="${TEAM_ID:-}"
[[ -n $TEAM ]] || TEAM=$(find_team || true)
[[ -n $TEAM ]] || die "no Apple Development certificate: create one in Xcode > Settings > Accounts > Manage Certificates"

if ! PROFILE=$(find_profile); then
  step "creating provisioning profile for $BUNDLE_ID..."
  provision || die "Xcode could not create a provisioning profile (see the errors above)"
  PROFILE=$(find_profile) || die "no provisioning profile for $TEAM.$BUNDLE_ID after provisioning"
fi
IDENTITY=$(find_identity) || die "no signing certificate in the keychain matches the provisioning profile"

step "packaging $APP_NAME..."
rm -rf "$APP"
mkdir -p "$APP"
# Copy the binary, rewriting the SDK version it claims (see SDK_OVERRIDE).
build_info=$(xcrun vtool -show-build "$BIN")
min_os=$(awk '/minos|version/ { print $2; exit }' <<<"$build_info")
if grep -q LC_BUILD_VERSION <<<"$build_info"; then
  xcrun vtool -set-build-version ios "$min_os" "$SDK_OVERRIDE" -replace -output "$APP/$EXE" "$BIN" >/dev/null
else
  xcrun vtool -set-version-min ios "$min_os" "$SDK_OVERRIDE" -replace -output "$APP/$EXE" "$BIN" >/dev/null
fi
[[ -d $ROOT/assets ]] && cp -R "$ROOT/assets" "$APP/assets"
cp "$PROFILE" "$APP/embedded.mobileprovision"
cat >"$APP/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key><string>en</string>
	<key>CFBundleDisplayName</key><string>$APP_NAME</string>
	<key>CFBundleExecutable</key><string>$EXE</string>
	<key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleName</key><string>$APP_NAME</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>${CARGO_PKG_VERSION:-0.1.0}</string>
	<key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
	<key>CFBundleVersion</key><string>1</string>
	<key>LSRequiresIPhoneOS</key><true/>
	<key>MinimumOSVersion</key><string>$MIN_IOS</string>
	<key>UIDeviceFamily</key><array><integer>1</integer></array>
	<key>UILaunchScreen</key><dict/>
	<key>UIRequiredDeviceCapabilities</key><array><string>arm64</string></array>
	<key>UIRequiresFullScreen</key><true/>
	<key>UIStatusBarHidden</key><true/>
	<key>UIViewControllerBasedStatusBarAppearance</key><false/>
</dict>
</plist>
EOF

step "signing..."
plutil -extract Entitlements xml1 -o "$WORK/entitlements.plist" "$WORK/profile.plist"
codesign --force --sign "$IDENTITY" --entitlements "$WORK/entitlements.plist" \
  --timestamp=none --generate-entitlement-der "$APP" >&2

step "installing on $DEVICE..."
xcrun devicectl device install app --device "$DEVICE" --quiet "$APP" >&2

step "launching..."
exec xcrun devicectl device process launch --device "$DEVICE" --terminate-existing --console \
  "$BUNDLE_ID" "$@"
