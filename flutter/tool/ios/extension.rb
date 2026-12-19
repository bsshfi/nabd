# يضيف ملحق الإشعارات NabdNotify لمشروع Xcode اللي يولّده flutter create (يشتغل على الماك في GitHub Actions)
require 'xcodeproj'
proj = Xcodeproj::Project.open('ios/Runner.xcodeproj')
app = proj.targets.find { |t| t.name == 'Runner' }
exit 0 if proj.targets.any? { |t| t.name == 'NabdNotify' }
ext = proj.new_target(:app_extension, 'NabdNotify', :ios, '15.0')
grp = proj.main_group.new_group('NabdNotify', 'NabdNotify')
ext.add_file_references(%w[NotificationService.swift NabdText.swift].map { |f| grp.new_reference(f) })
grp.new_reference('Info.plist')
grp.new_reference('NabdNotify.entitlements')
ext.build_configurations.each do |c|
  c.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER' => 'com.wamdarc.nabd.notify', 'PRODUCT_NAME' => '$(TARGET_NAME)', 'INFOPLIST_FILE' => 'NabdNotify/Info.plist', 'GENERATE_INFOPLIST_FILE' => 'NO',
    'CODE_SIGN_ENTITLEMENTS' => 'NabdNotify/NabdNotify.entitlements', 'CODE_SIGN_STYLE' => 'Automatic', 'SWIFT_VERSION' => '5.0', 'TARGETED_DEVICE_FAMILY' => '1,2', 'IPHONEOS_DEPLOYMENT_TARGET' => '15.0',
    'SKIP_INSTALL' => 'YES', 'APPLICATION_EXTENSION_API_ONLY' => 'YES', 'LD_RUNPATH_SEARCH_PATHS' => ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  )
end
app.add_dependency(ext)
embed = app.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
embed.add_file_reference(ext.product_reference).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
# لازم قبل Thin Binary وإلا Xcode يشتكي من دورة اعتماد
thin = app.build_phases.index { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
app.build_phases.move(embed, thin) if thin
app.build_configurations.each { |c| c.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements' }
# ملف Firebase (للإشعارات) لازم ينضاف لموارد التطبيق، مو بس ينحط في المجلد
if File.exist?('ios/Runner/GoogleService-Info.plist')
  app.resources_build_phase.add_file_reference(proj.main_group['Runner'].new_reference('GoogleService-Info.plist'))
end
proj.save
puts '✓ NabdNotify'
