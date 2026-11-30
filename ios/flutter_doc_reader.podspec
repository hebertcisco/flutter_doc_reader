Pod::Spec.new do |s|
  s.name             = 'flutter_doc_reader'
  s.version          = '0.1.0'
  s.summary          = 'Native document scanning and live recognition for Flutter.'
  s.description      = 'Document scanning with VisionKit and live recognition.'
  s.homepage         = 'https://github.com/hebertcisco/flutter_doc_reader'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'flutter_doc_reader' => 'support@example.com' }
  s.source           = { :path => '.' }
  s.ios.deployment_target = '16.0'
  s.swift_version = '5.9'
  s.dependency 'Flutter'
  s.source_files = 'Classes/**/*'
  s.frameworks = 'VisionKit', 'Vision', 'UIKit'
end
