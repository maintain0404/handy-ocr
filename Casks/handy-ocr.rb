cask "handy-ocr" do
  version "0.1.0"
  sha256 "70f405087089efe7833b4e8e0a55c5d952623ba92831e78414bcfac318ab2361"

  url "https://github.com/taeinmin/handy-ocr/releases/download/v#{version}/Handy-OCR-#{version}.zip"
  name "Handy OCR"
  desc "Capture a screen region and copy its recognized text"
  homepage "https://github.com/taeinmin/handy-ocr"

  depends_on :macos

  app "Handy OCR.app"

  zap trash: "~/Library/Application Support/HandyOCR"
end
