Pod::Spec.new do |s|
  s.name         = 'ShengwangInfra_iOS'
  s.version      = '1.3.0'
  s.summary      = 'Agora Infrastructure'
  s.homepage     = 'https://docs.agora.io/en/Agora%20Platform/downloads'
  s.license      = { :type => 'Copyright', :text => 'Copyright 2023 agora.io. All rights reserved.' }
  s.author       = { 'Agora Lab' => 'developer@agora.io' }
  s.platforms    = { :ios => '8.0' }
  s.source       = { :path => '.' }
  s.vendored_frameworks = 'aosl.xcframework'
  s.requires_arc = true
end
