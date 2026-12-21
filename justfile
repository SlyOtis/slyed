set dotenv-load

default:
    @just --list

build:
    swift build -c release

install:
    swift run -c release slyed install

test:
    SLYED_HOME={{justfile_directory()}} swift test

ed *args:
    swift run slyed {{args}}

deploy bump='patch':
    sbump {{bump}} --json editor/package.json@.version --push-version --auto --release
    bash packaging/release.sh
