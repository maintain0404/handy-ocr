cask "handy-ocr" do
  version "0.1.0"
  sha256 "159fa3570e147d7fe9625a073e0545b447be3bd5c060c03c4ab293a71171edcb"

  url "https://github.com/maintain0404/handy-ocr/releases/download/v#{version}/Handy-OCR-#{version}.zip"
  name "Handy OCR"
  desc "Capture a screen region and copy its recognized text"
  homepage "https://github.com/maintain0404/handy-ocr"

  depends_on :macos

  app "Handy OCR.app"

  zap trash: "~/Library/Application Support/HandyOCR"
end
