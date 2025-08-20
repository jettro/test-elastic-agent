#!/bin/bash

echo "🔧 Testing Elastic Agent Processors (Console Output)"
echo "====================================================="
echo "Input: sample.log"
echo "Output: stdout"
echo "Config: elastic-agent.yml"
echo ""

# Change to the script directory
cd "$(dirname "$0")"

# Add local elastic-agent to PATH
ELASTIC_AGENT_DIR="./elastic-agent-9.1.2-darwin-aarch64"
if [ -d "$ELASTIC_AGENT_DIR" ]; then
    export PATH="$ELASTIC_AGENT_DIR:$PATH"
    echo "✅ Added $ELASTIC_AGENT_DIR to PATH"
fi

# Check if elastic-agent is available
if ! command -v elastic-agent &> /dev/null; then
    echo "❌ ERROR: elastic-agent command not found"
    echo "Expected location: $ELASTIC_AGENT_DIR/elastic-agent"
    echo "Current PATH: $PATH"
    exit 1
fi

echo "✅ Found elastic-agent at: $(which elastic-agent)"

# Check if config file exists
if [ ! -f "elastic-agent.yml" ]; then
    echo "❌ ERROR: elastic-agent.yml not found"
    exit 1
fi

# Check if sample log file exists
if [ ! -f "sample.log" ]; then
    echo "❌ ERROR: sample.log not found"
    exit 1
fi

echo "🚀 Starting Elastic Agent..."
echo "📜 Processed logs will appear below:"
echo "===================================="

# Start the agent - agent logs go to stderr, processed data to stdout
CONFIG_FILE="$(pwd)/elastic-agent.yml"
#elastic-agent run -c "$CONFIG_FILE" 2>&1

# If you want to filter the logs using jq, you can uncomment the following line:
elastic-agent run -c "$CONFIG_FILE" 2>&1 | jq -rc '(.["log.logger"] // "" | ascii_downcase) as $logger | (.["message"] // "" | ascii_downcase) as $msg | select($logger != "monitoring") | select($logger != "add_docker_metadata") | select($logger != "processors.add_cloud_metadata")'

echo ""
echo "✅ Agent stopped"
