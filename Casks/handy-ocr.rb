cask "handy-ocr" do
  version "0.1.1"
  sha256 "2150b3e7fe8b1903f234bc96886db54acf0420a5fb8efbe7d60f16918f53cccd"

  url "https://github.com/maintain0404/handy-ocr/releases/download/v#{version}/Handy-OCR-#{version}.zip"
  name "Handy OCR"
  desc "Capture a screen region and copy its recognized text"
  homepage "https://github.com/maintain0404/handy-ocr"

  depends_on :macos

  app "Handy OCR.app"

  zap trash: "~/Library/Application Support/HandyOCR"
end
