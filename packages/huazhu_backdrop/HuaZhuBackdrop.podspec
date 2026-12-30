Pod::Spec.new do |s|
  s.name = 'HuaZhuBackdrop'
  s.version = '2.0.2'
  s.summary = 'HuaZhu shared controls'
  s.homepage = 'https://github.com/Kyant0/AndroidLiquidGlass'
  s.license = { :type => 'Apache-2.0', :file => 'LICENSE' }
  s.author = 'HuaZhu'
  s.source = { :path => '.' }
  s.platform = :ios, '16.0'
  s.vendored_frameworks = 'build/XCFrameworks/release/HuaZhuBackdrop.xcframework'
  s.libraries = 'c++'
  s.frameworks = 'Metal', 'UIKit', 'QuartzCore', 'CoreText'
end
