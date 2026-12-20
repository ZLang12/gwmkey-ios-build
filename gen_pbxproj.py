# -*- coding: utf-8 -*-
"""生成 Xcode project.pbxproj（传统 PBXGroup 结构，兼容 Xcode 14/15/16）"""
import hashlib, os

ROOT = os.path.dirname(os.path.abspath(__file__))
PB = os.path.join(ROOT, "GwmKeyiOS.xcodeproj")
os.makedirs(PB, exist_ok=True)

def gid(name):
    return hashlib.md5(name.encode()).hexdigest()[:24].upper()

# ---- IDs ----
ID = {
    "PROJECT": gid("PROJECT"),
    "MAINGROUP": gid("MAINGROUP"),
    "TARGET": gid("TARGET"),
    "PRODUCTS": gid("PRODUCTS"),
    "PRODUCTREF": gid("PRODUCTREF"),
    "SRCGRP": gid("SRCGRP"),
    "GRP_MODELS": gid("GRP_MODELS"),
    "GRP_NET": gid("GRP_NET"),
    "GRP_FEAT": gid("GRP_FEAT"),
    "GRP_THEME": gid("GRP_THEME"),
    "GRP_RES": gid("GRP_RES"),
    "PHASE_SRC": gid("PHASE_SRC"),
    "PHASE_FRW": gid("PHASE_FRW"),
    "PHASE_RES": gid("PHASE_RES"),
    "CFGLIST_P": gid("CFGLIST_P"),
    "CFGLIST_T": gid("CFGLIST_T"),
    "CFG_PD": gid("CFG_PD"),
    "CFG_PR": gid("CFG_PR"),
    "CFG_TD": gid("CFG_TD"),
    "CFG_TR": gid("CFG_TR"),
}

# 源文件：(标记, 文件名, 所属分组标记, 是否编译)
SOURCES = [
    ("APP",    "GwmKeyiOSApp.swift", "SRCGRP", True),
    ("VEHICLE","Vehicle.swift",      "GRP_MODELS", True),
    ("STATUS", "CarStatus.swift",    "GRP_MODELS", True),
    ("CMD",    "Command.swift",      "GRP_MODELS", True),
    ("ACCOUNT","Account.swift",      "GRP_MODELS", True),
    ("ENDPT",  "Endpoints.swift",    "GRP_NET", True),
    ("SIGNER", "AuthSigner.swift",   "GRP_NET", True),
    ("APPSIGN","AppSigner.swift",    "GRP_NET", True),
    ("GACRYPT","GACrypt.swift",      "GRP_NET", True),
    ("MD5",    "MD5.swift",          "GRP_NET", True),
    ("TOKEN",  "TokenStore.swift",   "GRP_NET", True),
    ("API",    "APIClient.swift",    "GRP_NET", True),
    ("GWCLIENT","GatewayClient.swift","GRP_NET", True),
    ("LOGIN",  "LoginView.swift",    "GRP_FEAT", True),
    ("CTRL",   "CarControlView.swift","GRP_FEAT", True),
    ("ROOT",   "RootView.swift",     "GRP_FEAT", True),
    ("SETTINGS","SettingsView.swift", "GRP_FEAT", True),
    ("SECPWD", "SecurityPasswordView.swift", "GRP_FEAT", True),
    ("LOCSVC", "LocationService.swift", "GRP_FEAT", True),
    ("THEME",  "Theme.swift",        "GRP_THEME", True),
]
for tag, fn, grp, comp in SOURCES:
    ID["FR_"+tag] = gid("FR_"+tag)
    if comp:
        ID["BF_"+tag] = gid("BF_"+tag)

ID["FR_INFO"] = gid("FR_INFO")
ID["FR_ASSETS"] = gid("FR_ASSETS")
ID["BF_ASSETS"] = gid("BF_ASSETS")

L = []
a = L.append

a("// !$*UTF8*$!")
a("{")
a("\tarchiveVersion = 1;")
a("\tclasses = {")
a("\t};")
a("\tobjectVersion = 56;")
a("\tobjects = {")

# PBXBuildFile
a("")
a("/* Begin PBXBuildFile section */")
for tag, fn, grp, comp in SOURCES:
    if comp:
        a("\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };" %
          (ID["BF_"+tag], fn, ID["FR_"+tag], fn))
a("\t\t%s /* Assets.xcassets in Resources */ = {isa = PBXBuildFile; fileRef = %s /* Assets.xcassets */; };" %
  (ID["BF_ASSETS"], ID["FR_ASSETS"]))
a("/* End PBXBuildFile section */")

# PBXFileReference
a("")
a("/* Begin PBXFileReference section */")
for tag, fn, grp, comp in SOURCES:
    a("\t\t%s /* %s */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = %s; sourceTree = \"<group>\"; };" %
      (ID["FR_"+tag], fn, fn))
a("\t\t%s /* Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = \"<group>\"; };" % ID["FR_INFO"])
a("\t\t%s /* Assets.xcassets */ = {isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = \"<group>\"; };" % ID["FR_ASSETS"])
a("\t\t%s /* GwmKeyiOS.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = GwmKeyiOS.app; sourceTree = BUILT_PRODUCTS_DIR; };" % ID["PRODUCTREF"])
a("/* End PBXFileReference section */")

# PBXFrameworksBuildPhase
a("")
a("/* Begin PBXFrameworksBuildPhase section */")
a("\t\t%s /* Frameworks */ = {" % ID["PHASE_FRW"])
a("\t\t\tisa = PBXFrameworksBuildPhase;")
a("\t\t\tbuildActionMask = 2147483647;")
a("\t\t\tfiles = (")
a("\t\t\t);")
a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
a("\t\t};")
a("/* End PBXFrameworksBuildPhase section */")

# PBXGroup
a("")
a("/* Begin PBXGroup section */")
a("\t\t%s = {" % ID["MAINGROUP"])
a("\t\t\tisa = PBXGroup;")
a("\t\t\tchildren = (")
a("\t\t\t\t%s /* GwmKeyiOS */," % ID["SRCGRP"])
a("\t\t\t\t%s /* Products */," % ID["PRODUCTS"])
a("\t\t\t);")
a("\t\t\tsourceTree = \"<group>\";")
a("\t\t};")
a("\t\t%s /* Products */ = {" % ID["PRODUCTS"])
a("\t\t\tisa = PBXGroup;")
a("\t\t\tchildren = (")
a("\t\t\t\t%s /* GwmKeyiOS.app */," % ID["PRODUCTREF"])
a("\t\t\t);")
a("\t\t\tname = Products;")
a("\t\t\tsourceTree = \"<group>\";")
a("\t\t};")
# source group
a("\t\t%s /* GwmKeyiOS */ = {" % ID["SRCGRP"])
a("\t\t\tisa = PBXGroup;")
a("\t\t\tchildren = (")
a("\t\t\t\t%s /* GwmKeyiOSApp.swift */," % ID["FR_APP"])
a("\t\t\t\t%s /* Models */," % ID["GRP_MODELS"])
a("\t\t\t\t%s /* Networking */," % ID["GRP_NET"])
a("\t\t\t\t%s /* Features */," % ID["GRP_FEAT"])
a("\t\t\t\t%s /* Theme */," % ID["GRP_THEME"])
a("\t\t\t\t%s /* Resources */," % ID["GRP_RES"])
a("\t\t\t\t%s /* Info.plist */," % ID["FR_INFO"])
a("\t\t\t);")
a("\t\t\tpath = GwmKeyiOS;")
a("\t\t\tsourceTree = \"<group>\";")
a("\t\t};")
group_files = {
    "GRP_MODELS": ("Models", ["VEHICLE","STATUS","CMD","ACCOUNT"]),
    "GRP_NET": ("Networking", ["ENDPT","SIGNER","APPSIGN","GACRYPT","MD5","TOKEN","API","GWCLIENT"]),
    "GRP_FEAT": ("Features", ["LOGIN","CTRL","ROOT","SETTINGS","SECPWD","LOCSVC"]),
    "GRP_THEME": ("Theme", ["THEME"]),
}
for gkey, (path, tags) in group_files.items():
    a("\t\t%s /* %s */ = {" % (ID[gkey], path))
    a("\t\t\tisa = PBXGroup;")
    a("\t\t\tchildren = (")
    for t in tags:
        fn = dict((x[0], x[1]) for x in SOURCES)[t]
        a("\t\t\t\t%s /* %s */," % (ID["FR_"+t], fn))
    a("\t\t\t);")
    a("\t\t\tpath = %s;" % path)
    a("\t\t\tsourceTree = \"<group>\";")
    a("\t\t};")
a("\t\t%s /* Resources */ = {" % ID["GRP_RES"])
a("\t\t\tisa = PBXGroup;")
a("\t\t\tchildren = (")
a("\t\t\t\t%s /* Assets.xcassets */," % ID["FR_ASSETS"])
a("\t\t\t);")
a("\t\t\tpath = Resources;")
a("\t\t\tsourceTree = \"<group>\";")
a("\t\t};")
a("/* End PBXGroup section */")

# PBXNativeTarget
a("")
a("/* Begin PBXNativeTarget section */")
a("\t\t%s /* GwmKeyiOS */ = {" % ID["TARGET"])
a("\t\t\tisa = PBXNativeTarget;")
a("\t\t\tbuildConfigurationList = %s /* Build configuration list for PBXNativeTarget \"GwmKeyiOS\" */;" % ID["CFGLIST_T"])
a("\t\t\tbuildPhases = (")
a("\t\t\t\t%s /* Sources */," % ID["PHASE_SRC"])
a("\t\t\t\t%s /* Frameworks */," % ID["PHASE_FRW"])
a("\t\t\t\t%s /* Resources */," % ID["PHASE_RES"])
a("\t\t\t);")
a("\t\t\tbuildRules = (")
a("\t\t\t);")
a("\t\t\tdependencies = (")
a("\t\t\t);")
a("\t\t\tname = GwmKeyiOS;")
a("\t\t\tproductName = GwmKeyiOS;")
a("\t\t\tproductReference = %s /* GwmKeyiOS.app */;" % ID["PRODUCTREF"])
a("\t\t\tproductType = \"com.apple.product-type.application\";")
a("\t\t};")
a("/* End PBXNativeTarget section */")

# PBXProject
a("")
a("/* Begin PBXProject section */")
a("\t\t%s /* Project object */ = {" % ID["PROJECT"])
a("\t\t\tisa = PBXProject;")
a("\t\t\tattributes = {")
a("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
a("\t\t\t\tLastUpgradeCheck = 1600;")
a("\t\t\t\tTargetAttributes = {")
a("\t\t\t\t\t%s = {" % ID["TARGET"])
a("\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;")
a("\t\t\t\t\t};")
a("\t\t\t\t};")
a("\t\t\t};")
a("\t\t\tbuildConfigurationList = %s /* Build configuration list for PBXProject \"GwmKeyiOS\" */;" % ID["CFGLIST_P"])
a("\t\t\tcompatibilityVersion = \"Xcode 14.0\";")
a("\t\t\tdevelopmentRegion = en;")
a("\t\t\thasScannedForEncodings = 0;")
a("\t\t\tknownRegions = (")
a("\t\t\t\ten,")
a("\t\t\t\tBase,")
a("\t\t\t);")
a("\t\t\tmainGroup = %s;" % ID["MAINGROUP"])
a("\t\t\tproductRefGroup = %s /* Products */;" % ID["PRODUCTS"])
a("\t\t\tprojectDirPath = \"\";")
a("\t\t\tprojectRoot = \"\";")
a("\t\t\ttargets = (")
a("\t\t\t\t%s /* GwmKeyiOS */," % ID["TARGET"])
a("\t\t\t);")
a("\t\t};")
a("/* End PBXProject section */")

# PBXResourcesBuildPhase
a("")
a("/* Begin PBXResourcesBuildPhase section */")
a("\t\t%s /* Resources */ = {" % ID["PHASE_RES"])
a("\t\t\tisa = PBXResourcesBuildPhase;")
a("\t\t\tbuildActionMask = 2147483647;")
a("\t\t\tfiles = (")
a("\t\t\t\t%s /* Assets.xcassets in Resources */," % ID["BF_ASSETS"])
a("\t\t\t);")
a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
a("\t\t};")
a("/* End PBXResourcesBuildPhase section */")

# PBXSourcesBuildPhase
a("")
a("/* Begin PBXSourcesBuildPhase section */")
a("\t\t%s /* Sources */ = {" % ID["PHASE_SRC"])
a("\t\t\tisa = PBXSourcesBuildPhase;")
a("\t\t\tbuildActionMask = 2147483647;")
a("\t\t\tfiles = (")
for tag, fn, grp, comp in SOURCES:
    if comp:
        a("\t\t\t\t%s /* %s in Sources */," % (ID["BF_"+tag], fn))
a("\t\t\t);")
a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
a("\t\t};")
a("/* End PBXSourcesBuildPhase section */")

# XCBuildConfiguration
def cfg_block(cid, name, is_target, is_debug):
    a("\t\t%s /* %s */ = {" % (cid, name))
    a("\t\t\tisa = XCBuildConfiguration;")
    a("\t\t\tbuildSettings = {")
    a("\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;")
    a("\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;")
    a("\t\t\t\tCODE_SIGN_STYLE = Automatic;")
    a("\t\t\t\tCURRENT_PROJECT_VERSION = 1;")
    a("\t\t\t\tDEVELOPMENT_TEAM = \"\";")
    a("\t\t\t\tENABLE_PREVIEWS = YES;")
    a("\t\t\t\tGENERATE_INFOPLIST_FILE = YES;")
    a("\t\t\t\tINFOPLIST_FILE = GwmKeyiOS/Info.plist;")
    a("\t\t\t\tINFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;")
    a("\t\t\t\tINFOPLIST_KEY_UILaunchScreen_Generation = YES;")
    a("\t\t\t\tINFOPLIST_KEY_UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait;")
    a("\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 16.0;")
    a("\t\t\t\tSDKROOT = iphoneos;")
    a("\t\t\t\tSUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";")
    a("\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (")
    a("\t\t\t\t\t\"$(inherited)\",")
    a("\t\t\t\t\t\"@executable_path/Frameworks\",")
    a("\t\t\t\t);")
    a("\t\t\t\tMARKETING_VERSION = 1.0;")
    a("\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.doubao.gwmkey.ios;")
    a("\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";")
    a("\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;")
    a("\t\t\t\tSWIFT_VERSION = 5.0;")
    a("\t\t\t\tTARGETED_DEVICE_FAMILY = \"1,2\";")
    if is_debug:
        a("\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;")
        a("\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;")
        a("\t\t\t\tONLY_ACTIVE_ARCH = YES;")
        a("\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;")
    else:
        a("\t\t\t\tDEBUG_INFORMATION_FORMAT = \"dwarf-with-dsym\";")
        a("\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;")
        a("\t\t\t\tVALIDATE_PRODUCT = YES;")
    a("\t\t\t};")
    a("\t\t\tname = %s;" % name)
    a("\t\t};")

a("")
a("/* Begin XCBuildConfiguration section */")
cfg_block(ID["CFG_PD"], "Debug", False, True)
cfg_block(ID["CFG_PR"], "Release", False, False)
cfg_block(ID["CFG_TD"], "Debug", True, True)
cfg_block(ID["CFG_TR"], "Release", True, False)
a("/* End XCBuildConfiguration section */")

# XCConfigurationList
a("")
a("/* Begin XCConfigurationList section */")
a("\t\t%s /* Build configuration list for PBXProject \"GwmKeyiOS\" */ = {" % ID["CFGLIST_P"])
a("\t\t\tisa = XCConfigurationList;")
a("\t\t\tbuildConfigurations = (")
a("\t\t\t\t%s /* Debug */," % ID["CFG_PD"])
a("\t\t\t\t%s /* Release */," % ID["CFG_PR"])
a("\t\t\t);")
a("\t\t\tdefaultConfigurationIsVisible = 0;")
a("\t\t\tdefaultConfigurationName = Release;")
a("\t\t};")
a("\t\t%s /* Build configuration list for PBXNativeTarget \"GwmKeyiOS\" */ = {" % ID["CFGLIST_T"])
a("\t\t\tisa = XCConfigurationList;")
a("\t\t\tbuildConfigurations = (")
a("\t\t\t\t%s /* Debug */," % ID["CFG_TD"])
a("\t\t\t\t%s /* Release */," % ID["CFG_TR"])
a("\t\t\t);")
a("\t\t\tdefaultConfigurationIsVisible = 0;")
a("\t\t\tdefaultConfigurationName = Release;")
a("\t\t};")
a("/* End XCConfigurationList section */")

a("\t};")
a("\trootObject = %s /* Project object */;" % ID["PROJECT"])
a("}")

out = "\n".join(L) + "\n"
with open(os.path.join(PB, "project.pbxproj"), "w", encoding="utf-8") as f:
    f.write(out)
print("written:", os.path.join(PB, "project.pbxproj"))
print("lines:", len(L))
