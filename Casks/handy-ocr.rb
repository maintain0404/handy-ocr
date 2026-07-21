cask "handy-ocr" do
  version "0.1.0"
  sha256 "3366e1bd80e070f002b9df7b74fdde0d631341be8e9f1a03faec68efae4b1312"

  url "https://github.com/maintain0404/handy-ocr/releases/download/v#{version}/Handy-OCR-#{version}.zip"
  name "Handy OCR"
  desc "Capture a screen region and copy its recognized text"
  homepage "https://github.com/maintain0404/handy-ocr"

  depends_on :macos

  app "Handy OCR.app"

  zap trash: "~/Library/Application Support/HandyOCR"
end
