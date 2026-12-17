cask "nanolight" do
  version "0.2.22"
  sha256 "baf98874939f78cf1a927c9b7bca9929976316c991253db059d1b49574704fb9"

  url "https://github.com/justrach/nanolight/releases/download/v#{version}/nanolight-macos-arm64.dmg"
  name "Nanolight"
  desc "Keyboard launcher for apps, math, search and Raycast extensions"
  homepage "https://github.com/justrach/nanolight"

  livecheck do
    url :url
    strategy :github_latest
  end

  # The app updates itself; brew only installs it the first time.
  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "Nanolight.app"
end
