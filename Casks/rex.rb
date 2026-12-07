# Installs the official macOS app through the dotfiles tap.
cask "rex" do
  version "1.0.0,2275"
  sha256 "6c3919eec1b5cca825a98fcbbcc49369d9663ae091cf3ec81db4a14d40a46dbd"

  url "https://blob.superlogical.com/public/rex-app/stable/Rex-#{version.csv.first}-#{version.csv.second}.dmg"
  name "Rex"
  desc "Native terminal and multiplexer"
  homepage "https://www.superlogical.com/rex"

  auto_updates true
  depends_on macos: :sequoia

  app "Rex.app"
end
