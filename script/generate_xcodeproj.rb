#!/usr/bin/env ruby
require 'fileutils'
gem 'xcodeproj', '= 1.27.0'
require 'xcodeproj'

ROOT = File.expand_path('..', __dir__)
PROJECT_PATH = File.join(ROOT, 'Clackinator.xcodeproj')
LEGACY_PROJECT_PATH = File.join(ROOT, 'KeyTok.xcodeproj')

lockfile = File.join(PROJECT_PATH, 'project.xcworkspace/xcshareddata/swiftpm/Package.resolved')
pins = File.read(lockfile) if File.exist?(lockfile)
[PROJECT_PATH, LEGACY_PROJECT_PATH].uniq.each do |path|
  FileUtils.rm_rf(path)
end

class ClackinatorProject < Xcodeproj::Project
  def generate_uuid
    @next_id = (@next_id || 0) + 1
    format('%024X', @next_id)
  end
end

project = ClackinatorProject.new(PROJECT_PATH)
project.root_object.attributes['LastUpgradeCheck'] = '1640'

main_group = project.main_group
app_group = main_group.new_group('App', 'App')
app_direct_group = app_group.new_group('Direct', 'Direct')
app_store_group = app_group.new_group('AppStore', 'AppStore')

core_group = main_group.new_group('Core', 'Core')
core_app_group = core_group.new_group('App', 'App')
core_audio_group = core_group.new_group('Audio', 'Audio')
core_input_group = core_group.new_group('Input', 'Input')
core_models_group = core_group.new_group('Models', 'Models')
core_support_group = core_group.new_group('Support', 'Support')
core_ui_group = core_group.new_group('UI', 'UI')

tests_group = main_group.new_group('Tests', 'Tests')
tests_core_group = tests_group.new_group('ClackinatorCoreTests', 'ClackinatorCoreTests')
config_group = main_group.new_group('Config', 'Config')
scripts_group = main_group.new_group('script', 'script')
docs_group = main_group.new_group('docs', 'docs')
github_group = main_group.new_group('.github', '.github')
github_workflows_group = github_group.new_group('workflows', 'workflows')
homebrew_group = main_group.new_group('Homebrew', 'Homebrew')
homebrew_casks_group = homebrew_group.new_group('Casks', 'Casks')

file_refs = {}

{
  app_direct_group => %w[
    DirectAppDelegate.swift
    ClackinatorDirectApp.swift
  ],
  app_store_group => %w[
    AppStoreAppDelegate.swift
    ClackinatorAppStoreApp.swift
  ],
  core_app_group => %w[
    ClackinatorCoordinator.swift
    ClackinatorLifecycle.swift
    SettingsWindowController.swift
  ],
  core_audio_group => %w[
    AudioPlaybackEngine.swift
    CustomSoundPackStore.swift
    SampledSoundPackRenderer.swift
    SoundPack.swift
    SoundPackCatalog.swift
    SoundPackLibrary.swift
    SoundSynthesis.swift
  ],
  core_input_group => %w[
    EventTapKeyboardEventSource.swift
    KeyClassifier.swift
    KeyboardEventSource.swift
    KeyboardEventSourceFactory.swift
    MonitorKeyboardEventSource.swift
  ],
  core_models_group => %w[
    AppChannel.swift
    KeyClass.swift
    KeyEvent.swift
  ],
  core_support_group => %w[
    KeyboardPermissionManager.swift
    KeyboardPermissionStatus.swift
    ClackinatorLogger.swift
    LaunchAtLoginManager.swift
  ],
  core_ui_group => %w[
    MenuBarContentView.swift
    MenuBarLabelView.swift
    SettingsWindowView.swift
  ],
  tests_core_group => %w[
    AudioTestSupport.swift
    CustomSoundPackStoreTests.swift
    KeyClassifierTests.swift
    ClackinatorCoordinatorTests.swift
    SampledSoundPackRendererTests.swift
    SoundPackLibraryTests.swift
  ],
  config_group => %w[
    Clackinator.icns
    PrivacyInfo.xcprivacy
    ClackinatorAppStore-Info.plist
    ClackinatorAppStore.entitlements
    ClackinatorDirect-Info.plist
  ],
  scripts_group => %w[
    build_and_run.sh
    generate_xcodeproj.rb
    package_direct_release.sh
    render_homebrew_cask.rb
  ],
  docs_group => %w[
    app-store-validation.md
    release.md
  ],
  github_workflows_group => %w[
    ci.yml
    direct-release.yml
  ],
  homebrew_casks_group => %w[
    clackinator.rb.erb
  ]
}.each do |group, paths|
  paths.each do |path|
    file_refs[path] = group.new_file(path)
  end
end

direct_target = project.new_target(:application, 'ClackinatorDirect', :osx, '14.0', nil, :swift, 'Clackinator')
app_store_target = project.new_target(:application, 'ClackinatorAppStore', :osx, '14.0', nil, :swift, 'Clackinator')
core_target = project.new_target(:framework, 'ClackinatorCore', :osx, '14.0', nil, :swift, 'ClackinatorCore')
test_target = project.new_target(:unit_test_bundle, 'ClackinatorCoreTests', :osx, '14.0', nil, :swift, 'ClackinatorCoreTests')

core_source_files = %w[
  App/ClackinatorCoordinator.swift
  App/ClackinatorLifecycle.swift
  App/SettingsWindowController.swift
  Audio/AudioPlaybackEngine.swift
  Audio/CustomSoundPackStore.swift
  Audio/SampledSoundPackRenderer.swift
  Audio/SoundPack.swift
  Audio/SoundPackCatalog.swift
  Audio/SoundPackLibrary.swift
  Audio/SoundSynthesis.swift
  Input/EventTapKeyboardEventSource.swift
  Input/KeyClassifier.swift
  Input/KeyboardEventSource.swift
  Input/KeyboardEventSourceFactory.swift
  Input/MonitorKeyboardEventSource.swift
  Models/AppChannel.swift
  Models/KeyClass.swift
  Models/KeyEvent.swift
  Support/KeyboardPermissionManager.swift
  Support/KeyboardPermissionStatus.swift
  Support/ClackinatorLogger.swift
  Support/LaunchAtLoginManager.swift
  UI/MenuBarContentView.swift
  UI/MenuBarLabelView.swift
  UI/SettingsWindowView.swift
]

direct_source_files = %w[
  Direct/DirectAppDelegate.swift
  Direct/ClackinatorDirectApp.swift
]

app_store_source_files = %w[
  AppStore/AppStoreAppDelegate.swift
  AppStore/ClackinatorAppStoreApp.swift
]

test_source_files = %w[
  ClackinatorCoreTests/AudioTestSupport.swift
  ClackinatorCoreTests/CustomSoundPackStoreTests.swift
  ClackinatorCoreTests/KeyClassifierTests.swift
  ClackinatorCoreTests/ClackinatorCoordinatorTests.swift
  ClackinatorCoreTests/SampledSoundPackRendererTests.swift
  ClackinatorCoreTests/SoundPackLibraryTests.swift
]

core_target.add_file_references(core_source_files.map { |path| file_refs[File.basename(path)] })
core_target.resources_build_phase.add_file_reference(file_refs['PrivacyInfo.xcprivacy'], true)
direct_target.add_file_references(direct_source_files.map { |path| file_refs[File.basename(path)] })
app_store_target.add_file_references(app_store_source_files.map { |path| file_refs[File.basename(path)] })
test_target.add_file_references(test_source_files.map { |path| file_refs[File.basename(path)] })

[direct_target, app_store_target, test_target].each do |target|
  target.add_dependency(core_target)
  target.frameworks_build_phase.add_file_reference(core_target.product_reference, true)
end

[direct_target, app_store_target].each do |target|
  target.resources_build_phase.add_file_reference(file_refs['Clackinator.icns'], true)
  target.resources_build_phase.add_file_reference(file_refs['PrivacyInfo.xcprivacy'], true)
  embed_phase = target.copy_files_build_phases.find { |phase| phase.display_name == 'Embed Frameworks' } || target.new_copy_files_build_phase('Embed Frameworks')
  embed_phase.dst_subfolder_spec = '10'
  build_file = embed_phase.add_file_reference(core_target.product_reference, true)
  build_file.settings = { 'ATTRIBUTES' => ['CodeSignOnCopy', 'RemoveHeadersOnCopy'] }
end

common_target_settings = {
  'MACOSX_DEPLOYMENT_TARGET' => '14.0',
  'SWIFT_VERSION' => '5.0',
  'MARKETING_VERSION' => '1.0',
  'CURRENT_PROJECT_VERSION' => '4',
  'CLANG_ENABLE_MODULES' => 'YES',
  'ENABLE_HARDENED_RUNTIME' => 'YES',
  'SWIFT_STRICT_CONCURRENCY' => 'minimal'
}

project.build_configurations.each do |configuration|
  configuration.build_settings['DEBUG_INFORMATION_FORMAT'] = configuration.name == 'Release' ? 'dwarf-with-dsym' : 'dwarf'
end

core_target.build_configurations.each do |configuration|
  configuration.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
  configuration.build_settings.merge!(common_target_settings)
  configuration.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.clackinator.core'
  configuration.build_settings['PRODUCT_NAME'] = 'ClackinatorCore'
  configuration.build_settings['DEFINES_MODULE'] = 'YES'
  configuration.build_settings['GENERATE_INFOPLIST_FILE'] = 'YES'
  configuration.build_settings['SKIP_INSTALL'] = 'YES'
  configuration.build_settings['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/../Frameworks', '@loader_path/../Frameworks']

  if configuration.name == 'Debug'
    configuration.build_settings['CODE_SIGNING_ALLOWED'] = 'NO'
    configuration.build_settings['CODE_SIGNING_REQUIRED'] = 'NO'
  end
end

direct_target.build_configurations.each do |configuration|
  configuration.build_settings.merge!(common_target_settings)
  configuration.build_settings['MARKETING_VERSION'] = '1.1'
  configuration.build_settings['CURRENT_PROJECT_VERSION'] = '5'
  configuration.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.clackinator.direct'
  configuration.build_settings['PRODUCT_NAME'] = 'Clackinator'
  configuration.build_settings['GENERATE_INFOPLIST_FILE'] = 'NO'
  configuration.build_settings['INFOPLIST_FILE'] = 'Config/ClackinatorDirect-Info.plist'
  configuration.build_settings['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/../Frameworks']
  configuration.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
  configuration.build_settings['SWIFT_EMIT_LOC_STRINGS'] = 'YES'

  if configuration.name == 'Debug'
    configuration.build_settings['CODE_SIGNING_ALLOWED'] = 'NO'
    configuration.build_settings['CODE_SIGNING_REQUIRED'] = 'NO'
  end
end

app_store_target.build_configurations.each do |configuration|
  configuration.build_settings.merge!(common_target_settings)
  configuration.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.clackinator.appstore'
  configuration.build_settings['PRODUCT_NAME'] = 'Clackinator'
  configuration.build_settings['GENERATE_INFOPLIST_FILE'] = 'NO'
  configuration.build_settings['INFOPLIST_FILE'] = 'Config/ClackinatorAppStore-Info.plist'
  configuration.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Config/ClackinatorAppStore.entitlements'
  configuration.build_settings['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/../Frameworks']
  configuration.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
  configuration.build_settings['SWIFT_EMIT_LOC_STRINGS'] = 'YES'

  if configuration.name == 'Debug'
    configuration.build_settings['CODE_SIGNING_ALLOWED'] = 'NO'
    configuration.build_settings['CODE_SIGNING_REQUIRED'] = 'NO'
  end
end

test_target.build_configurations.each do |configuration|
  configuration.build_settings.merge!(common_target_settings)
  configuration.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.clackinator.coretests'
  configuration.build_settings['PRODUCT_NAME'] = 'ClackinatorCoreTests'
  configuration.build_settings['GENERATE_INFOPLIST_FILE'] = 'YES'
  configuration.build_settings['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@loader_path/../Frameworks', '@executable_path/../Frameworks']
  configuration.build_settings['TEST_HOST'] = ''
  configuration.build_settings['BUNDLE_LOADER'] = ''

  if configuration.name == 'Debug'
    configuration.build_settings['CODE_SIGNING_ALLOWED'] = 'NO'
    configuration.build_settings['CODE_SIGNING_REQUIRED'] = 'NO'
  end
end

app_store_target.product_reference.name = 'Clackinator (App Store).app'
sparkle = project.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference)
sparkle.repositoryURL = 'https://github.com/sparkle-project/Sparkle'
sparkle.requirement = { 'kind' => 'exactVersion', 'version' => '2.11.0' }
project.root_object.package_references << sparkle
product = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
product.package = sparkle
product.product_name = 'Sparkle'
direct_target.package_product_dependencies << product
link = project.new(Xcodeproj::Project::Object::PBXBuildFile)
link.product_ref = product
direct_target.frameworks_build_phase.files << link

project.predictabilize_uuids

def save_scheme(project_path, scheme_name, build_targets:, launch_target: nil, test_target: nil)
  scheme = Xcodeproj::XCScheme.new
  build_targets.each do |target|
    scheme.add_build_target(target)
  end

  if test_target
    scheme.add_test_target(test_target)
    scheme.test_action.code_coverage_enabled = true
  end

  scheme.set_launch_target(launch_target) if launch_target
  scheme.profile_action.build_configuration = 'Release'
  scheme.archive_action.build_configuration = 'Release'
  scheme.save_as(project_path, scheme_name, true)
end

save_scheme(
  project.path,
  'ClackinatorDirect',
  build_targets: [core_target, direct_target],
  launch_target: direct_target,
  test_target: test_target
)

save_scheme(
  project.path,
  'ClackinatorAppStore',
  build_targets: [core_target, app_store_target],
  launch_target: app_store_target
)

project.save
if pins
  FileUtils.mkdir_p(File.dirname(lockfile))
  File.write(lockfile, pins)
end
