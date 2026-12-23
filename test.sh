#!/bin/bash
set -eu
cd "$(dirname "$0")"
./build.sh test
export OFFICE_TEST_ROOT
OFFICE_TEST_ROOT="$(mktemp -d "$PWD/build/fixture.XXXXXXXX")"
export HOME="$OFFICE_TEST_ROOT" CLAUDE_CONFIG_DIR="$OFFICE_TEST_ROOT/.claude"
mkdir -p "$CLAUDE_CONFIG_DIR/projects/fixture"
echo '{"sessionId":"test","type":"assistant","message":{"id":"m","content":[{"type":"tool_use","name":"Read"}],"usage":{"input_tokens":23,"output_tokens":10}}}' > "$CLAUDE_CONFIG_DIR/projects/fixture/test.jsonl"
./build/OfficeTest.app/Contents/MacOS/PixelOffice
