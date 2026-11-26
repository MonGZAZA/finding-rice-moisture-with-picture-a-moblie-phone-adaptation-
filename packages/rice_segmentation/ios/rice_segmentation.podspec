Pod::Spec.new do |s|
  s.name = 'rice_segmentation'
  s.version = '0.1.0'
  s.summary = 'Background Lite inference for the rice-paddy segmentation model.'
  s.description = s.summary
  s.homepage = 'https://github.com/MonGZAZA/finding-rice-moisture-with-picture-a-moblie-phone-adaptation-'
  s.author = 'MoistureMate contributors'
  s.license = { :type => 'UNLICENSED' }
  s.source = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.public_header_files = 'Classes/**/*.h'
  s.dependency 'Flutter'
  s.dependency 'LibTorch-Lite', '1.13.0.1'
  s.platform = :ios, '12.0'
  s.static_framework = true
  s.requires_arc = true
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
    'HEADER_SEARCH_PATHS' => '$(inherited) "${PODS_ROOT}/LibTorch-Lite/install/include" "${PODS_ROOT}/LibTorch-Lite/src"'
  }
end
