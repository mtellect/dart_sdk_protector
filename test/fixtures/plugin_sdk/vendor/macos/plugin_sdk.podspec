Pod::Spec.new do |s|
  s.name             = 'plugin_sdk'
  s.version          = '1.0.0'
  s.summary          = 'Protected Flutter plugin fixture.'
  s.description      = 'Protected Flutter plugin fixture.'
  s.homepage         = 'https://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Example' => 'example@example.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'FlutterMacOS'
  s.platform         = :osx, '10.14'
  s.swift_version    = '5.0'
end
