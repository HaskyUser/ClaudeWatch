"""Generate a dependency-free, single-target watchOS + companion Xcode project.
Run with Python 3 on Windows or macOS. No API keys or signing credentials needed.
"""
from pathlib import Path
import hashlib
import json

ROOT = Path(__file__).resolve().parents[1]
objects = {}

def uid(name):
    return hashlib.sha256(name.encode()).hexdigest()[:24].upper()

def add(identity, isa, **fields):
    key = uid(identity)
    objects[key] = dict(isa=isa, **fields)
    return key

def encode(value, indent=0):
    if isinstance(value, dict):
        return '{\n' + ''.join('\t' * (indent + 1) + json.dumps(k) + ' = ' + encode(v, indent + 1) + ';\n' for k, v in value.items()) + '\t' * indent + '}'
    if isinstance(value, list):
        return '(' + ', '.join(encode(v, indent) for v in value) + ')'
    return json.dumps(str(value), ensure_ascii=False)

products = {}
target_ids = {name: uid('target-' + name) for name in ['ClaudePhone', 'ClaudeWatch']}
for name in target_ids:
    products[name] = add('product-' + name, 'PBXFileReference', explicitFileType='wrapper.application', includeInIndex=0, path=name + '.app', sourceTree='BUILT_PRODUCTS_DIR')

groups = []
refs = {}
for folder in ['Phone', 'Watch', 'Shared']:
    children = []
    for source in sorted((ROOT / folder).glob('*.swift')):
        ref = add(str(source.relative_to(ROOT)), 'PBXFileReference', lastKnownFileType='sourcecode.swift', path=source.name, sourceTree='<group>')
        refs[str(source.relative_to(ROOT)).replace('\\', '/')] = ref
        children.append(ref)
    groups.append(add('group-' + folder, 'PBXGroup', children=children, path=folder, sourceTree='<group>'))

product_group = add('products', 'PBXGroup', children=list(products.values()), name='Products', sourceTree='<group>')
main = add('main', 'PBXGroup', children=groups + [product_group], sourceTree='<group>')

base = dict(SWIFT_VERSION='5.0', CODE_SIGN_STYLE='Automatic', GENERATE_INFOPLIST_FILE='YES', CURRENT_PROJECT_VERSION='1', MARKETING_VERSION='0.1.0', ENABLE_USER_SCRIPT_SANDBOXING='YES')

def config_list(name, settings):
    configs = []
    for mode in ['Debug', 'Release']:
        values = dict(settings)
        values['SWIFT_OPTIMIZATION_LEVEL'] = '-Onone' if mode == 'Debug' else '-O'
        if mode == 'Debug': values['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG'
        configs.append(add(name + mode, 'XCBuildConfiguration', buildSettings=values, name=mode))
    return add(name + 'configs', 'XCConfigurationList', buildConfigurations=configs, defaultConfigurationIsVisible=0, defaultConfigurationName='Release')

for name, folder in [('ClaudePhone', 'Phone'), ('ClaudeWatch', 'Watch')]:
    build_files = [add(name + path, 'PBXBuildFile', fileRef=ref) for path, ref in refs.items() if path.startswith((folder + '/', 'Shared/'))]
    sources = add(name + 'sources', 'PBXSourcesBuildPhase', buildActionMask=2147483647, files=build_files, runOnlyForDeploymentPostprocessing=0)
    resources = add(name + 'resources', 'PBXResourcesBuildPhase', buildActionMask=2147483647, files=[], runOnlyForDeploymentPostprocessing=0)
    frameworks = add(name + 'frameworks', 'PBXFrameworksBuildPhase', buildActionMask=2147483647, files=[], runOnlyForDeploymentPostprocessing=0)
    phases = [sources, frameworks, resources]
    dependencies = []
    settings = dict(base)
    if folder == 'Phone':
        settings.update(PRODUCT_BUNDLE_IDENTIFIER='personal.claudewatch.phone', SDKROOT='iphoneos', SUPPORTED_PLATFORMS='iphoneos iphonesimulator', IPHONEOS_DEPLOYMENT_TARGET='17.0', TARGETED_DEVICE_FAMILY='1', INFOPLIST_KEY_CFBundleDisplayName='Claude Watch', INFOPLIST_KEY_NSSpeechRecognitionUsageDescription='Распознавание записанного на часах вопроса.', INFOPLIST_KEY_UILaunchScreen_Generation='YES')
        embed_file = add('embed-watch-file', 'PBXBuildFile', fileRef=products['ClaudeWatch'], settings={'ATTRIBUTES': ['RemoveHeadersOnCopy']})
        phases.append(add('embed-watch', 'PBXCopyFilesBuildPhase', buildActionMask=2147483647, dstPath='$(CONTENTS_FOLDER_PATH)/Watch', dstSubfolderSpec=16, files=[embed_file], name='Embed Watch Content', runOnlyForDeploymentPostprocessing=0))
        proxy = add('watch-proxy', 'PBXContainerItemProxy', containerPortal=uid('project'), proxyType=1, remoteGlobalIDString=target_ids['ClaudeWatch'], remoteInfo='ClaudeWatch')
        dependencies.append(add('watch-dependency', 'PBXTargetDependency', target=target_ids['ClaudeWatch'], targetProxy=proxy))
    else:
        settings.update(PRODUCT_BUNDLE_IDENTIFIER='personal.claudewatch.phone.watchkitapp', SDKROOT='watchos', SUPPORTED_PLATFORMS='watchos watchsimulator', WATCHOS_DEPLOYMENT_TARGET='10.0', TARGETED_DEVICE_FAMILY='4', SKIP_INSTALL='YES', INFOPLIST_KEY_CFBundleDisplayName='Claude', INFOPLIST_KEY_WKApplication='YES', INFOPLIST_KEY_WKCompanionAppBundleIdentifier='personal.claudewatch.phone', INFOPLIST_KEY_WKWatchOnly='NO', INFOPLIST_KEY_NSMicrophoneUsageDescription='Запись вопроса для Claude.')
    settings['PRODUCT_NAME'] = '$(TARGET_NAME)'
    add('target-' + name, 'PBXNativeTarget', buildConfigurationList=config_list(name, settings), buildPhases=phases, buildRules=[], dependencies=dependencies, name=name, productName=name, productReference=products[name], productType='com.apple.product-type.application')

project = add('project', 'PBXProject', attributes={'BuildIndependentTargetsInParallel': 'YES', 'LastUpgradeCheck': '1600'}, buildConfigurationList=config_list('project', {'CLANG_ENABLE_MODULES': 'YES', 'SWIFT_STRICT_CONCURRENCY': 'minimal'}), compatibilityVersion='Xcode 14.0', developmentRegion='ru', hasScannedForEncodings=0, knownRegions=['ru', 'en', 'Base'], mainGroup=main, productRefGroup=product_group, projectDirPath='', projectRoot='', targets=list(target_ids.values()))
destination = ROOT / 'ClaudeWatch.xcodeproj'
destination.mkdir(exist_ok=True)
(destination / 'project.pbxproj').write_text('// !$*UTF8*$!\n' + encode(dict(archiveVersion=1, classes={}, objectVersion=56, objects=objects, rootObject=project)) + '\n', encoding='utf-8')

schemes = destination / 'xcshareddata' / 'xcschemes'
schemes.mkdir(parents=True, exist_ok=True)
for name, target_id in target_ids.items():
    ref = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_id}" BuildableName="{name}.app" BlueprintName="{name}" ReferencedContainer="container:ClaudeWatch.xcodeproj"/>'
    (schemes / (name + '.xcscheme')).write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{ref}</BuildActionEntry></BuildActionEntries></BuildAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{ref}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{ref}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''', encoding='utf-8')
print('Generated', destination)
