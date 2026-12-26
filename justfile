set dotenv-load

default:
    @just --list

[working-directory: 'macos']
build:
    swift build -c release

[working-directory: 'macos']
install:
    swift run -c release slyed install

[working-directory: 'macos']
test:
    SLYED_HOME={{justfile_directory()}}/macos swift test

[working-directory: 'macos']
ed *args:
    swift run slyed {{args}}

deploy bump='patch':
    sbump {{bump}} --json macos/editor/package.json@.version --push-version --auto --release
    bash macos/packaging/release.sh
