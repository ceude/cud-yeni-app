"""Writes Bagsmith.xcodeproj/project.pbxproj in the classic format (objectVersion 56) that
Xcode 14 and 15 can open. Every file under Bagsmith/ is listed explicitly, so run this again
after adding or removing files: python3 tools/gen_xcodeproj.py"""
import hashlib, os

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
APP = "Bagsmith"
# Folders Xcode treats as a single resource.
BUNDLES = (".xcassets",)
SKIP = {".DS_Store", "Info.plist"}


def oid(*parts):
    """Stable 24-hex-digit object id, so regenerating gives the same file."""
    return hashlib.md5("/".join(parts).encode()).hexdigest()[:24].upper()


def kind(name):
    ext = os.path.splitext(name)[1]
    return {".swift": "sourcecode.swift", ".xcassets": "folder.assetcatalog", ".xcstrings": "text.json.xcstrings",
            ".ttf": "file", ".json": "text.json", ".plist": "text.plist.xml", ".xcprivacy": "text.xml", ".entitlements": "text.plist.entitlements"}.get(ext, "file")


def scan(rel):
    """Returns (subgroups, files) for a folder, both sorted."""
    groups, files = [], []
    for name in sorted(os.listdir(os.path.join(ROOT, rel)), key=str.lower):
        if name in SKIP:
            continue
        path = rel + "/" + name  # always "/", so ids match whether this runs on a Mac or on Windows
        if os.path.isdir(os.path.join(ROOT, path)) and not name.endswith(BUNDLES):
            groups.append(path)
        else:
            files.append(path)
    return groups, files


objects = {}  # id -> (isa, body lines)
sources, resources = [], []


def add_group(rel):
    gid = oid("group", rel)
    groups, files = scan(rel)
    children = []
    for g in groups:
        children.append((add_group(g), os.path.basename(g)))
    for f in files:
        fid = oid("file", f)
        name = os.path.basename(f)
        objects[fid] = ("PBXFileReference", f"{{isa = PBXFileReference; lastKnownFileType = {kind(name)}; path = \"{name}\"; sourceTree = \"<group>\"; }}", name)
        bid = oid("build", f)
        if name.endswith(".swift"):
            sources.append((bid, fid, name))
        elif name.endswith(".entitlements"):
            pass  # read by code signing (CODE_SIGN_ENTITLEMENTS), never copied into the app
        else:
            resources.append((bid, fid, name))
        children.append((fid, name))
    body = "{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n" + "".join(f"\t\t\t\t{c} /* {n} */,\n" for c, n in children) + \
        f"\t\t\t);\n\t\t\tpath = \"{os.path.basename(rel)}\";\n\t\t\tsourceTree = \"<group>\";\n\t\t}}"
    objects[gid] = ("PBXGroup", body, os.path.basename(rel))
    return gid


app_group = add_group(APP)

MAIN, PRODUCTS = oid("main"), oid("products")
PRODUCT, TARGET, PROJECT = oid("product"), oid("target"), oid("project")
SRC_PHASE, RES_PHASE, FW_PHASE = oid("phase.sources"), oid("phase.resources"), oid("phase.frameworks")
PROJ_LIST, TARGET_LIST = oid("list.project"), oid("list.target")
PROJ_DEBUG, PROJ_RELEASE = oid("config.project.debug"), oid("config.project.release")
TGT_DEBUG, TGT_RELEASE = oid("config.target.debug"), oid("config.target.release")

COMMON = """ALWAYS_SEARCH_USER_PATHS = NO;
ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;
CLANG_ANALYZER_NONNULL = YES;
CLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
CLANG_ENABLE_MODULES = YES;
CLANG_ENABLE_OBJC_ARC = YES;
CLANG_WARN_BOOL_CONVERSION = YES;
CLANG_WARN_CONSTANT_CONVERSION = YES;
CLANG_WARN_EMPTY_BODY = YES;
CLANG_WARN_ENUM_CONVERSION = YES;
CLANG_WARN_INFINITE_RECURSION = YES;
CLANG_WARN_INT_CONVERSION = YES;
CLANG_WARN_UNREACHABLE_CODE = YES;
COPY_PHASE_STRIP = NO;
ENABLE_STRICT_OBJC_MSGSEND = YES;
ENABLE_USER_SCRIPT_SANDBOXING = YES;
GCC_C_LANGUAGE_STANDARD = gnu17;
GCC_NO_COMMON_BLOCKS = YES;
GCC_WARN_64_TO_32_BIT_CONVERSION = YES;
GCC_WARN_UNDECLARED_SELECTOR = YES;
GCC_WARN_UNINITIALIZED_AUTOS = YES_AGGRESSIVE;
GCC_WARN_UNUSED_FUNCTION = YES;
GCC_WARN_UNUSED_VARIABLE = YES;
IPHONEOS_DEPLOYMENT_TARGET = 17.0;
LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
SDKROOT = iphoneos;"""
PROJ_DEBUG_EXTRA = """DEBUG_INFORMATION_FORMAT = dwarf;
ENABLE_TESTABILITY = YES;
GCC_DYNAMIC_NO_PIC = NO;
GCC_OPTIMIZATION_LEVEL = 0;
GCC_PREPROCESSOR_DEFINITIONS = (
\t"DEBUG=1",
\t"$(inherited)",
);
MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
ONLY_ACTIVE_ARCH = YES;
SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
SWIFT_OPTIMIZATION_LEVEL = "-Onone";"""
PROJ_RELEASE_EXTRA = """DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
ENABLE_NS_ASSERTIONS = NO;
MTL_ENABLE_DEBUG_INFO = NO;
SWIFT_COMPILATION_MODE = wholemodule;
VALIDATE_PRODUCT = YES;"""
TARGET_SETTINGS = """ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
CODE_SIGN_STYLE = Automatic;
DEVELOPMENT_TEAM = 6QN3H6992K;
CURRENT_PROJECT_VERSION = 1;
ENABLE_PREVIEWS = YES;
GENERATE_INFOPLIST_FILE = YES;
INFOPLIST_FILE = Bagsmith/Info.plist;
INFOPLIST_KEY_CFBundleDisplayName = Bagsmith;
INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO;
INFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.lifestyle";
INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
INFOPLIST_KEY_UILaunchScreen_Generation = YES;
INFOPLIST_KEY_UIRequiresFullScreen = YES;
INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = UIInterfaceOrientationPortrait;
INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = UIInterfaceOrientationPortrait;
LD_RUNPATH_SEARCH_PATHS = (
\t"$(inherited)",
\t"@executable_path/Frameworks",
);
MARKETING_VERSION = 1.0.0;
PRODUCT_BUNDLE_IDENTIFIER = com.ceude.bagsmith;
PRODUCT_NAME = "$(TARGET_NAME)";
SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
SUPPORTS_MACCATALYST = NO;
SWIFT_EMIT_LOC_STRINGS = YES;
SWIFT_VERSION = 5.0;
TARGETED_DEVICE_FAMILY = "1,2";"""


def settings(text):
    return "".join(f"\t\t\t\t{line}\n" for line in text.split("\n"))


def config(cid, name, text):
    return cid, "XCBuildConfiguration", f"{{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n{settings(text)}\t\t\t}};\n\t\t\tname = {name};\n\t\t}}", name


def phase(pid, isa, name, items):
    files = "".join(f"\t\t\t\t{b} /* {n} in {name} */,\n" for b, _, n in items)
    return f"{{\n\t\t\tisa = {isa};\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n{files}\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}}"


sections = {}

# The tests that tap through the app live in their own bundle and never ship with it.
TAPS_FILE, TAPS_BUILD, TAPS_PRODUCT, TAPS, TAPS_LIST = (oid("taps", x) for x in ("file", "build", "product", "target", "list"))
TAPS_SRC, TAPS_FW, TAPS_DEP, TAPS_PROXY = (oid("taps", x) for x in ("sources", "frameworks", "dependency", "proxy"))
TAPS_DEBUG, TAPS_RELEASE = oid("taps", "debug"), oid("taps", "release")
TAPS_SETTINGS = """CODE_SIGN_STYLE = Automatic;
GENERATE_INFOPLIST_FILE = YES;
PRODUCT_BUNDLE_IDENTIFIER = com.ceude.bagsmith.taps;
PRODUCT_NAME = "$(TARGET_NAME)";
SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
SWIFT_VERSION = 5.0;
TARGETED_DEVICE_FAMILY = "1,2";
TEST_TARGET_NAME = Bagsmith;"""


def put(isa, id_, body, comment):
    sections.setdefault(isa, []).append((id_, body, comment))


for id_, (isa, body, comment) in objects.items():
    put(isa, id_, body, comment)
for b, f, n in sources:
    put("PBXBuildFile", b, f"{{isa = PBXBuildFile; fileRef = {f} /* {n} */; }}", f"{n} in Sources")
for b, f, n in resources:
    put("PBXBuildFile", b, f"{{isa = PBXBuildFile; fileRef = {f} /* {n} */; }}", f"{n} in Resources")
put("PBXFileReference", PRODUCT, "{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Bagsmith.app; sourceTree = BUILT_PRODUCTS_DIR; }", "Bagsmith.app")
put("PBXGroup", MAIN, f"{{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n\t\t\t\t{app_group} /* {APP} */,\n\t\t\t\t{TAPS_FILE} /* Taps.swift */,\n\t\t\t\t{PRODUCTS} /* Products */,\n\t\t\t);\n\t\t\tsourceTree = \"<group>\";\n\t\t}}", "")
put("PBXGroup", PRODUCTS, f"{{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n\t\t\t\t{PRODUCT} /* Bagsmith.app */,\n\t\t\t\t{TAPS_PRODUCT} /* BagsmithTaps.xctest */,\n\t\t\t);\n\t\t\tname = Products;\n\t\t\tsourceTree = \"<group>\";\n\t\t}}", "Products")
put("PBXSourcesBuildPhase", SRC_PHASE, phase(SRC_PHASE, "PBXSourcesBuildPhase", "Sources", sources), "Sources")
put("PBXResourcesBuildPhase", RES_PHASE, phase(RES_PHASE, "PBXResourcesBuildPhase", "Resources", resources), "Resources")
put("PBXFrameworksBuildPhase", FW_PHASE, phase(FW_PHASE, "PBXFrameworksBuildPhase", "Frameworks", []), "Frameworks")
put("PBXNativeTarget", TARGET, f"""{{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {TARGET_LIST} /* Build configuration list for PBXNativeTarget "Bagsmith" */;
\t\t\tbuildPhases = (
\t\t\t\t{SRC_PHASE} /* Sources */,
\t\t\t\t{FW_PHASE} /* Frameworks */,
\t\t\t\t{RES_PHASE} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = Bagsmith;
\t\t\tproductName = Bagsmith;
\t\t\tproductReference = {PRODUCT} /* Bagsmith.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}}""", "Bagsmith")
put("PBXFileReference", TAPS_FILE, "{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; name = Taps.swift; path = Tests/BagsmithTaps/Taps.swift; sourceTree = SOURCE_ROOT; }", "Taps.swift")
put("PBXFileReference", TAPS_PRODUCT, "{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = BagsmithTaps.xctest; sourceTree = BUILT_PRODUCTS_DIR; }", "BagsmithTaps.xctest")
put("PBXBuildFile", TAPS_BUILD, f"{{isa = PBXBuildFile; fileRef = {TAPS_FILE} /* Taps.swift */; }}", "Taps.swift in Sources")
put("PBXSourcesBuildPhase", TAPS_SRC, phase(TAPS_SRC, "PBXSourcesBuildPhase", "Sources", [(TAPS_BUILD, TAPS_FILE, "Taps.swift")]), "Sources")
put("PBXFrameworksBuildPhase", TAPS_FW, phase(TAPS_FW, "PBXFrameworksBuildPhase", "Frameworks", []), "Frameworks")
put("PBXContainerItemProxy", TAPS_PROXY, f"{{\n\t\t\tisa = PBXContainerItemProxy;\n\t\t\tcontainerPortal = {PROJECT} /* Project object */;\n\t\t\tproxyType = 1;\n\t\t\tremoteGlobalIDString = {TARGET};\n\t\t\tremoteInfo = Bagsmith;\n\t\t}}", "PBXContainerItemProxy")
put("PBXTargetDependency", TAPS_DEP, f"{{\n\t\t\tisa = PBXTargetDependency;\n\t\t\ttarget = {TARGET} /* Bagsmith */;\n\t\t\ttargetProxy = {TAPS_PROXY} /* PBXContainerItemProxy */;\n\t\t}}", "PBXTargetDependency")
put("PBXNativeTarget", TAPS, f"""{{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {TAPS_LIST} /* Build configuration list for PBXNativeTarget "BagsmithTaps" */;
\t\t\tbuildPhases = (
\t\t\t\t{TAPS_SRC} /* Sources */,
\t\t\t\t{TAPS_FW} /* Frameworks */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t{TAPS_DEP} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = BagsmithTaps;
\t\t\tproductName = BagsmithTaps;
\t\t\tproductReference = {TAPS_PRODUCT} /* BagsmithTaps.xctest */;
\t\t\tproductType = "com.apple.product-type.bundle.ui-testing";
\t\t}}""", "BagsmithTaps")
put("PBXProject", PROJECT, f"""{{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1500;
\t\t\t\tLastUpgradeCheck = 1500;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{TARGET} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;
\t\t\t\t\t}};
\t\t\t\t\t{TAPS} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;
\t\t\t\t\t\tTestTargetID = {TARGET};
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {PROJ_LIST} /* Build configuration list for PBXProject "Bagsmith" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t\ttr,
\t\t\t\tde,
\t\t\t\tes,
\t\t\t\tja,
\t\t\t\tko,
\t\t\t\tfr,
\t\t\t);
\t\t\tmainGroup = {MAIN};
\t\t\tproductRefGroup = {PRODUCTS} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{TARGET} /* Bagsmith */,
\t\t\t\t{TAPS} /* BagsmithTaps */,
\t\t\t);
\t\t}}""", "Project object")
for cid, isa, body, name in [config(PROJ_DEBUG, "Debug", COMMON + "\n" + PROJ_DEBUG_EXTRA), config(PROJ_RELEASE, "Release", COMMON + "\n" + PROJ_RELEASE_EXTRA),
                             config(TGT_DEBUG, "Debug", TARGET_SETTINGS), config(TGT_RELEASE, "Release", TARGET_SETTINGS),
                             config(TAPS_DEBUG, "Debug", TAPS_SETTINGS), config(TAPS_RELEASE, "Release", TAPS_SETTINGS)]:
    put(isa, cid, body, name)
for lid, debug, release, label in [(PROJ_LIST, PROJ_DEBUG, PROJ_RELEASE, 'PBXProject "Bagsmith"'), (TARGET_LIST, TGT_DEBUG, TGT_RELEASE, 'PBXNativeTarget "Bagsmith"'),
                                   (TAPS_LIST, TAPS_DEBUG, TAPS_RELEASE, 'PBXNativeTarget "BagsmithTaps"')]:
    put("XCConfigurationList", lid, f"{{\n\t\t\tisa = XCConfigurationList;\n\t\t\tbuildConfigurations = (\n\t\t\t\t{debug} /* Debug */,\n\t\t\t\t{release} /* Release */,\n\t\t\t);\n\t\t\tdefaultConfigurationIsVisible = 0;\n\t\t\tdefaultConfigurationName = Release;\n\t\t}}", f"Build configuration list for {label}")

out = ["// !$*UTF8*$!", "{", "\tarchiveVersion = 1;", "\tclasses = {", "\t};", "\tobjectVersion = 56;", "\tobjects = {"]
for isa in sorted(sections):
    out.append(f"\n/* Begin {isa} section */")
    for id_, body, comment in sorted(sections[isa]):
        c = f" /* {comment} */" if comment else ""
        out.append(f"\t\t{id_}{c} = {body};")
    out.append(f"/* End {isa} section */")
out += ["\t};", f"\trootObject = {PROJECT} /* Project object */;", "}", ""]
path = os.path.join(ROOT, "Bagsmith.xcodeproj", "project.pbxproj")
open(path, "w", encoding="utf-8", newline="\n").write("\n".join(out))
print(f"{path}: {len(sources)} sources, {len(resources)} resources")

# A shared scheme, committed with the project: Xcode Cloud only builds schemes in xcshareddata.
SCHEME = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1520" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{TARGET}" BuildableName = "{APP}.app" BlueprintName = "{APP}" ReferencedContainer = "container:{APP}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference skipped = "NO">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{TAPS}" BuildableName = "BagsmithTaps.xctest" BlueprintName = "BagsmithTaps" ReferencedContainer = "container:{APP}.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{TARGET}" BuildableName = "{APP}.app" BlueprintName = "{APP}" ReferencedContainer = "container:{APP}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{TARGET}" BuildableName = "{APP}.app" BlueprintName = "{APP}" ReferencedContainer = "container:{APP}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
sdir = os.path.join(ROOT, "Bagsmith.xcodeproj", "xcshareddata", "xcschemes")
os.makedirs(sdir, exist_ok=True)
open(os.path.join(sdir, f"{APP}.xcscheme"), "w", encoding="utf-8", newline="\n").write(SCHEME)
