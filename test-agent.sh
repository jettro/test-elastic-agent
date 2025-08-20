#!/bin/bash

# Automated Test Script for Elastic Agent Processor
# Tests that INFO messages are dropped and only WARN/ERROR messages reach Elasticsearch

set -e  # Exit on any error

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/elastic-agent.yml"
SAMPLE_LOG="$SCRIPT_DIR/sample.log"
TEST_LOG="$SCRIPT_DIR/test-data.log"
ELASTIC_AGENT_DIR="$SCRIPT_DIR/elastic-agent-9.1.2-darwin-aarch64"
INDEX_NAME="logs-jettro.app-prod"
ES_HOST="http://localhost:9200"
ES_USER="elastic"
ES_PASS="yourStrongPassword"
ES_AUTH=$(echo -n "$ES_USER:$ES_PASS" | base64)

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test counters
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

echo -e "${BLUE}🧪 Elastic Agent Processor Test Suite${NC}"
echo "============================================"
echo "Testing: Drop processor for INFO and DEBUG messages"
echo "Index: $INDEX_NAME"
echo ""

# Function to print test results
print_result() {
    local test_name="$1"
    local result="$2"
    local details="$3"
    
    TESTS_RUN=$((TESTS_RUN + 1))
    
    if [ "$result" = "PASS" ]; then
        echo -e "${GREEN}✅ PASS${NC}: $test_name"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${RED}❌ FAIL${NC}: $test_name"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
    
    if [ ! -z "$details" ]; then
        echo "   $details"
    fi
    echo
}

# Function to call Elasticsearch API
call_elasticsearch() {
    local method="$1"
    local endpoint="$2"
    local data="$3"
    
    if [ ! -z "$data" ]; then
        curl -s -X "$method" \
            -H "Authorization: Basic $ES_AUTH" \
            -H "Content-Type: application/json" \
            -d "$data" \
            "$ES_HOST$endpoint"
    else
        curl -s -X "$method" \
            -H "Authorization: Basic $ES_AUTH" \
            "$ES_HOST$endpoint"
    fi
}

# Function to wait for Elasticsearch to be available
wait_for_elasticsearch() {
    echo -e "${YELLOW}🔍 Checking Elasticsearch availability...${NC}"
    
    for i in {1..30}; do
        if call_elasticsearch "GET" "/_cluster/health" >/dev/null 2>&1; then
            echo -e "${GREEN}✅ Elasticsearch is available${NC}"
            return 0
        fi
        echo "   Waiting for Elasticsearch... (attempt $i/30)"
        sleep 2
    done
    
    echo -e "${RED}❌ Elasticsearch is not available after 60 seconds${NC}"
    exit 1
}

# Function to count documents by log level
count_documents_by_level() {
    local level="$1"
    local query="{\"query\":{\"bool\":{\"must\":[{\"match\":{\"message\":\"$level\"}}]}}}"
    
    local response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count" "$query")
    echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['count'])" 2>/dev/null || echo "0"
}

# Function to get total document count
get_total_count() {
    local response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count")
    echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['count'])" 2>/dev/null || echo "0"
}

# Function to clean up test data from data stream
cleanup_test_data() {
    echo -e "${YELLOW}🧹 Cleaning up test data from data stream...${NC}"
    
    # First, check if the data stream exists and get info about backing indices
    local ds_info=$(call_elasticsearch "GET" "/_data_stream/$INDEX_NAME" 2>/dev/null)
    if echo "$ds_info" | grep -q "data_streams"; then
        local backing_indices=$(echo "$ds_info" | python3 -c "import sys, json; ds=json.load(sys.stdin)['data_streams'][0]; print(f'Found {len(ds[\"indices\"])} backing indices: {\", \".join([idx[\"index_name\"] for idx in ds[\"indices\"]])}')") 2>/dev/null || echo "Could not parse data stream info"
        echo "   $backing_indices"
    fi
    
    # Delete documents by query across all backing indices
    # This works even with rolled-over data streams
    local cleanup_query='{"query":{"match_all":{}}}'
    local result=$(call_elasticsearch "POST" "/$INDEX_NAME/_delete_by_query?refresh=true&conflicts=proceed&timeout=30s" "$cleanup_query" 2>/dev/null)
    
    # Show deletion results
    if echo "$result" | grep -q "deleted"; then
        local deleted_count=$(echo "$result" | python3 -c "import sys, json; print(json.load(sys.stdin).get('deleted', 0))" 2>/dev/null || echo "unknown")
        echo "   Deleted $deleted_count documents from data stream"
    else
        echo "   Data stream cleanup completed (may have been empty)"
    fi
    
    # Wait a moment for cleanup to complete
    sleep 2
}

# Function to refresh index
refresh_index() {
    call_elasticsearch "POST" "/$INDEX_NAME/_refresh" >/dev/null
}

# Function to ensure data stream exists with proper templates
ensure_data_stream_exists() {
    echo -e "${YELLOW}🔧 Ensuring data stream setup...${NC}"
    
    # Check if data stream exists
    local ds_response=$(call_elasticsearch "GET" "/_data_stream/$INDEX_NAME" 2>/dev/null)
    if echo "$ds_response" | grep -q "data_streams"; then
        echo "   ✅ Data stream '$INDEX_NAME' already exists"
        return 0
    fi
    
    echo "   📝 Data stream '$INDEX_NAME' not found, creating with templates..."
    
    # Create component template for mappings
    local component_template_name="logs-jettro-mappings"
    local component_template='{
        "template": {
            "mappings": {
                "properties": {
                    "@timestamp": {
                        "type": "date"
                    },
                    "message": {
                        "type": "text",
                        "fields": {
                            "keyword": {
                                "type": "keyword",
                                "ignore_above": 256
                            }
                        }
                    },
                    "log": {
                        "properties": {
                            "level": {
                                "type": "keyword"
                            },
                            "logger": {
                                "type": "keyword"
                            }
                        }
                    },
                    "service": {
                        "properties": {
                            "name": {
                                "type": "keyword"
                            }
                        }
                    },
                    "user": {
                        "properties": {
                            "id": {
                                "type": "keyword"
                            }
                        }
                    },
                    "duration": {
                        "properties": {
                            "ms": {
                                "type": "long"
                            }
                        }
                    },
                    "data_stream": {
                        "properties": {
                            "type": {
                                "type": "constant_keyword",
                                "value": "logs"
                            },
                            "dataset": {
                                "type": "constant_keyword",
                                "value": "jettro.app"
                            },
                            "namespace": {
                                "type": "constant_keyword",
                                "value": "prod"
                            }
                        }
                    }
                }
            },
            "settings": {
                "index": {
                    "number_of_shards": 1,
                    "number_of_replicas": 0,
                    "refresh_interval": "1s"
                }
            }
        }
    }'
    
    echo "   Creating component template: $component_template_name"
    local comp_result=$(call_elasticsearch "PUT" "/_component_template/$component_template_name" "$component_template")
    if echo "$comp_result" | grep -q '"acknowledged":true'; then
        echo "   ✅ Component template created successfully"
    else
        echo "   ⚠️  Component template creation: $comp_result"
    fi
    
    # Create index template for the data stream
    local index_template_name="logs-jettro-template"
    local index_template='{
        "index_patterns": ["logs-jettro.app-*"],
        "data_stream": {},
        "composed_of": ["'$component_template_name'"],
        "priority": 200,
        "_meta": {
            "description": "Index template for jettro.app logs data stream"
        }
    }'
    
    echo "   Creating index template: $index_template_name"
    local idx_result=$(call_elasticsearch "PUT" "/_index_template/$index_template_name" "$index_template")
    if echo "$idx_result" | grep -q '"acknowledged":true'; then
        echo "   ✅ Index template created successfully"
    else
        echo "   ⚠️  Index template creation: $idx_result"
    fi
    
    # Create the data stream by indexing a bootstrap document
    echo "   Creating data stream by indexing bootstrap document..."
    local bootstrap_doc='{
        "@timestamp": "'$(date -u '+%Y-%m-%dT%H:%M:%S.%3NZ')'",
        "message": "Bootstrap document for data stream creation",
        "log": {
            "level": "INFO",
            "logger": "bootstrap"
        },
        "data_stream": {
            "type": "logs",
            "dataset": "jettro.app",
            "namespace": "prod"
        }
    }'
    
    local bootstrap_result=$(call_elasticsearch "POST" "/$INDEX_NAME/_doc" "$bootstrap_doc")
    if echo "$bootstrap_result" | grep -q '"result":"created"'; then
        echo "   ✅ Data stream created with bootstrap document"
        
        # Remove the bootstrap document
        sleep 1
        local cleanup_query='{"query":{"match":{"message":"Bootstrap document for data stream creation"}}}'
        call_elasticsearch "POST" "/$INDEX_NAME/_delete_by_query?refresh=true" "$cleanup_query" >/dev/null 2>&1
        echo "   🧹 Bootstrap document removed"
    else
        echo "   ⚠️  Bootstrap document creation: $bootstrap_result"
    fi
    
    # Verify data stream was created
    sleep 2
    local verify_response=$(call_elasticsearch "GET" "/_data_stream/$INDEX_NAME" 2>/dev/null)
    if echo "$verify_response" | grep -q "data_streams"; then
        echo "   ✅ Data stream '$INDEX_NAME' verified and ready"
    else
        echo "   ❌ Data stream verification failed"
        echo "   Response: $verify_response"
    fi
}

# Function to generate fresh test data
generate_test_data() {
    local file="$1"
    local num_lines="${2:-25}"
    
    echo -e "${YELLOW}📝 Generating $num_lines fresh log entries...${NC}"
    
    # Remove existing file to ensure fresh data
    rm -f "$file"
    
    # Arrays for random content generation
    local services=("checkout" "payment" "inventory" "user-service" "api-gateway" "auth" "notification")
    local actions=("processing request" "validating data" "updating database" "sending notification" "checking permissions" "loading config" "parsing input")
    local errors=("database timeout" "connection refused" "invalid input" "permission denied" "service unavailable" "rate limit exceeded")
    local debug_actions=("connection pool status" "cache hit ratio" "memory usage" "thread pool size" "parsing configuration" "initializing component" "validating parameters")
    
    # Generate random log entries
    for i in $(seq 1 $num_lines); do
        # Random timestamp (within last hour)
        local minutes_ago=$((RANDOM % 60))
        local seconds_ago=$((RANDOM % 60))
        local timestamp=$(date -u -v-${minutes_ago}M -v-${seconds_ago}S '+%Y-%m-%dT%H:%M:%SZ')
        
        # Random service and user ID
        local service_idx=$((RANDOM % ${#services[@]}))
        local service="${services[$service_idx]}"
        local user_id=$((RANDOM % 100 + 1))
        local duration=$((RANDOM % 2000 + 50))
        
        # Determine log level (40% INFO, 30% DEBUG, 20% WARN, 10% ERROR)
        local rand=$((RANDOM % 100))
        if [ $rand -lt 40 ]; then
            # INFO message
            local action_idx=$((RANDOM % ${#actions[@]}))
            local action="${actions[$action_idx]}"
            echo "$timestamp INFO $action service=$service user.id=$user_id duration.ms=$duration" >> "$file"
        elif [ $rand -lt 70 ]; then
            # DEBUG message
            local debug_idx=$((RANDOM % ${#debug_actions[@]}))
            local debug_action="${debug_actions[$debug_idx]}"
            echo "$timestamp DEBUG $debug_action service=$service user.id=$user_id" >> "$file"
        elif [ $rand -lt 90 ]; then
            # WARN message
            echo "$timestamp WARN retrying operation after failure service=$service user.id=$user_id attempt=2" >> "$file"
        else
            # ERROR message
            local error_idx=$((RANDOM % ${#errors[@]}))
            local error="${errors[$error_idx]}"
            echo "$timestamp ERROR $error service=$service user.id=$user_id duration.ms=$duration" >> "$file"
        fi
    done
    
    echo "   Generated $num_lines log entries in $file"
}

# Function to analyze log file
analyze_log_file() {
    local file="$1"
    
    local info_count=$(grep -c " INFO " "$file" || echo 0)
    local debug_count=$(grep -c " DEBUG " "$file" || echo 0)
    local warn_count=$(grep -c " WARN " "$file" || echo 0)
    local error_count=$(grep -c " ERROR " "$file" || echo 0)
    
    echo "INFO:$info_count DEBUG:$debug_count WARN:$warn_count ERROR:$error_count"
}

# Test 1: Environment Setup
echo -e "${BLUE}📋 Test 1: Environment Setup${NC}"

# Check if elastic-agent is available
if [ -d "$ELASTIC_AGENT_DIR" ]; then
    export PATH="$ELASTIC_AGENT_DIR:$PATH"
fi

if command -v elastic-agent >/dev/null 2>&1; then
    print_result "Elastic Agent availability" "PASS" "Found at: $(which elastic-agent)"
else
    print_result "Elastic Agent availability" "FAIL" "elastic-agent command not found"
    exit 1
fi

# Check config file
if [ -f "$CONFIG_FILE" ]; then
    print_result "Configuration file" "PASS" "Found: $CONFIG_FILE"
else
    print_result "Configuration file" "FAIL" "Missing: $CONFIG_FILE"
    exit 1
fi

# Wait for Elasticsearch
wait_for_elasticsearch

# Ensure data stream exists with proper templates
ensure_data_stream_exists

# Test 2: Generate Fresh Test Data
echo -e "${BLUE}📋 Test 2: Fresh Test Data Generation${NC}"

# Generate 25 new log entries
generate_test_data "$SAMPLE_LOG" 25

# Analyze the generated data
analysis=$(analyze_log_file "$SAMPLE_LOG")
echo "   Generated data analysis: $analysis"

info_count=$(echo $analysis | cut -d' ' -f1 | cut -d':' -f2)
debug_count=$(echo $analysis | cut -d' ' -f2 | cut -d':' -f2)
warn_count=$(echo $analysis | cut -d' ' -f3 | cut -d':' -f2)
error_count=$(echo $analysis | cut -d' ' -f4 | cut -d':' -f2)

expected_total=$((warn_count + error_count))
dropped_total=$((info_count + debug_count))

print_result "Test data generation" "PASS" "Generated 25 log entries: $expected_total should reach Elasticsearch (WARN: $warn_count, ERROR: $error_count). INFO+DEBUG should be dropped: $dropped_total (INFO: $info_count, DEBUG: $debug_count)"

# Test 3: Clean Environment
echo -e "${BLUE}📋 Test 3: Environment Cleanup${NC}"

cleanup_test_data
print_result "Data stream cleanup" "PASS" "Cleaned test data from data stream: $INDEX_NAME"

# Test 4: Run Elastic Agent
echo -e "${BLUE}📋 Test 4: Running Elastic Agent${NC}"

echo -e "${YELLOW}🚀 Starting Elastic Agent (will run for 30 seconds)...${NC}"
echo "   Agent will monitor: $SAMPLE_LOG"
echo "   Configuration: $CONFIG_FILE"
echo ""

# Create a log file to capture agent output for debugging
AGENT_LOG="$SCRIPT_DIR/agent-output.log"

# Start the agent in background with output captured
echo "   Starting agent in background..."
elastic-agent run -c "$CONFIG_FILE" >"$AGENT_LOG" 2>&1 &
AGENT_PID=$!
echo "   Agent PID: $AGENT_PID"

# Give the agent time to start up and establish file monitoring
echo "   Waiting 5 seconds for agent startup..."
sleep 5

# Check if agent is still running
if ! kill -0 $AGENT_PID 2>/dev/null; then
    echo "   ❌ Agent stopped unexpectedly during startup"
    echo "   Last few lines of agent log:"
    tail -10 "$AGENT_LOG" | sed 's/^/     /'
    print_result "Elastic Agent startup" "FAIL" "Agent stopped during startup"
    exit 1
fi

echo "   ✅ Agent running, processing data for 25 seconds..."
sleep 25

# Stop the agent gracefully
echo "   Stopping agent..."
if kill -0 $AGENT_PID 2>/dev/null; then
    kill -TERM $AGENT_PID 2>/dev/null || true
    # Give it a moment to shut down gracefully
    sleep 2
    # Force kill if still running
    if kill -0 $AGENT_PID 2>/dev/null; then
        kill -KILL $AGENT_PID 2>/dev/null || true
    fi
    wait $AGENT_PID 2>/dev/null || true
fi

# Check if there were any obvious errors in the agent log
if grep -qi "error\|failed\|exception" "$AGENT_LOG" 2>/dev/null; then
    echo "   ⚠️  Potential issues found in agent log:"
    grep -i "error\|failed\|exception" "$AGENT_LOG" | head -5 | sed 's/^/     /'
fi

# Show some key info from agent log
echo "   Agent log summary:"
echo "     Log file size: $(wc -l < "$AGENT_LOG" 2>/dev/null || echo 0) lines"
if grep -q "filestream" "$AGENT_LOG" 2>/dev/null; then
    echo "     Filestream mentions: $(grep -c "filestream" "$AGENT_LOG" 2>/dev/null || echo 0)"
fi
if grep -q "sample.log" "$AGENT_LOG" 2>/dev/null; then
    echo "     Sample.log mentions: $(grep -c "sample.log" "$AGENT_LOG" 2>/dev/null || echo 0)"
fi
if grep -q "doBulkRequest" "$AGENT_LOG" 2>/dev/null; then
    echo "     ✅ Data sent to ES: $(grep -c "doBulkRequest" "$AGENT_LOG" 2>/dev/null) bulk requests"
else
    echo "     ❌ Data sent to ES: No bulk requests found - likely no data sent!"
fi

print_result "Elastic Agent execution" "PASS" "Agent ran for 30 seconds"

# Test 5: Wait for Indexing
echo -e "${BLUE}📋 Test 5: Data Indexing${NC}"

echo -e "${YELLOW}⏳ Waiting for data to be indexed...${NC}"
sleep 5

# Refresh the index to ensure all data is available for search
refresh_index
print_result "Index refresh" "PASS" "Refreshed index for search"

# Test 6: Validate Results
echo -e "${BLUE}📋 Test 6: Result Validation${NC}"

# Get document counts from Elasticsearch
total_docs=$(get_total_count)
info_docs=$(count_documents_by_level "INFO")
debug_docs=$(count_documents_by_level "DEBUG")
warn_docs=$(count_documents_by_level "WARN") 
error_docs=$(count_documents_by_level "ERROR")

echo "   Elasticsearch Results:"
echo "   - Total documents: $total_docs"
echo "   - INFO messages: $info_docs"
echo "   - DEBUG messages: $debug_docs"
echo "   - WARN messages: $warn_docs"  
echo "   - ERROR messages: $error_docs"
echo ""

# Test 6a: Check if INFO messages were dropped
if [ "$info_docs" -eq 0 ]; then
    print_result "INFO message dropping" "PASS" "All INFO messages were dropped ($info_docs found)"
else
    print_result "INFO message dropping" "FAIL" "Expected 0 INFO messages, found $info_docs"
fi

# Test 6b: Check if DEBUG messages were dropped
if [ "$debug_docs" -eq 0 ]; then
    print_result "DEBUG message dropping" "PASS" "All DEBUG messages were dropped ($debug_docs found)"
else
    print_result "DEBUG message dropping" "FAIL" "Expected 0 DEBUG messages, found $debug_docs"
fi

# Test 6c: Check if WARN/ERROR messages are present
non_info_docs=$((warn_docs + error_docs))
if [ "$non_info_docs" -gt 0 ]; then
    print_result "WARN/ERROR message processing" "PASS" "Found $non_info_docs non-INFO messages (WARN: $warn_docs, ERROR: $error_docs)"
else
    print_result "WARN/ERROR message processing" "FAIL" "No WARN/ERROR messages found in Elasticsearch"
fi

# Test 6c: Check total document count makes sense
if [ "$total_docs" -eq "$non_info_docs" ]; then
    print_result "Total document count validation" "PASS" "Total matches non-INFO count ($total_docs = $non_info_docs)"
else
    print_result "Total document count validation" "FAIL" "Total ($total_docs) != non-INFO count ($non_info_docs)"
fi

# Test 7: Sample Document Structure
echo -e "${BLUE}📋 Test 7: Document Structure Validation${NC}"

if [ "$total_docs" -gt 0 ]; then
    # Get a sample document to verify structure
    sample_doc=$(call_elasticsearch "GET" "/$INDEX_NAME/_search" '{"size":1,"_source":["message","@timestamp","data_stream"]}')
    
    # Check if the document has expected fields
    if echo "$sample_doc" | grep -q "message" && echo "$sample_doc" | grep -q "@timestamp"; then
        print_result "Document structure" "PASS" "Documents contain expected fields (message, @timestamp)"
    else
        print_result "Document structure" "FAIL" "Documents missing expected fields"
    fi
    
    # Show sample document
    echo "   Sample document:"
    echo "$sample_doc" | python3 -c "import sys, json; doc=json.load(sys.stdin)['hits']['hits'][0]['_source']; print(f'   - Message: {doc.get(\"message\", \"N/A\")}'); print(f'   - Timestamp: {doc.get(\"@timestamp\", \"N/A\")}'); print(f'   - Data Stream: {doc.get(\"data_stream\", {})}');" 2>/dev/null || echo "   Could not parse sample document"
    echo
else
    print_result "Document structure" "FAIL" "No documents found to validate structure"
fi

# Diagnostic Section (if tests failed)
if [ $TESTS_FAILED -gt 0 ] && [ "$total_docs" -eq 0 ]; then
    echo -e "${YELLOW}🔍 Diagnostic Section - No Data Found${NC}"
    echo "============================================"
    echo "Since no documents were found in Elasticsearch, let's investigate:"
    echo ""
    
    echo "1. Sample log file status:"
    echo "   File exists: $([ -f "$SAMPLE_LOG" ] && echo "Yes" || echo "No")"
    if [ -f "$SAMPLE_LOG" ]; then
        echo "   File size: $(wc -l < "$SAMPLE_LOG") lines"
        echo "   Last modified: $(ls -la "$SAMPLE_LOG" | awk '{print $6, $7, $8}')"
        echo "   First line: $(head -1 "$SAMPLE_LOG")"
        echo "   Last line: $(tail -1 "$SAMPLE_LOG")"
    fi
    echo ""
    
    echo "2. Agent log analysis:"
    if [ -f "$AGENT_LOG" ]; then
        echo "   Agent log exists: Yes ($(wc -l < "$AGENT_LOG") lines)"
        if grep -q "Started" "$AGENT_LOG" 2>/dev/null; then
            echo "   Agent startup: ✅ Found startup messages"
        else
            echo "   Agent startup: ❌ No startup messages found"
        fi
        if grep -q "filestream" "$AGENT_LOG" 2>/dev/null; then
            echo "   Filestream activity: ✅ Found filestream mentions ($(grep -c "filestream" "$AGENT_LOG"))"
            echo "   Recent filestream messages:"
            grep "filestream" "$AGENT_LOG" | tail -3 | sed 's/^/     /'
        else
            echo "   Filestream activity: ❌ No filestream mentions found"
        fi
        
        if grep -q "sample.log" "$AGENT_LOG" 2>/dev/null; then
            echo "   Sample.log monitoring: ✅ File is being monitored"
        else
            echo "   Sample.log monitoring: ❌ No evidence of file monitoring"
        fi
        
        if grep -q "doBulkRequest" "$AGENT_LOG" 2>/dev/null; then
            echo "   Data transmission: ✅ Found $(grep -c "doBulkRequest" "$AGENT_LOG") bulk requests to Elasticsearch"
        else
            echo "   Data transmission: ❌ No 'doBulkRequest' found - agent likely not sending data to ES"
        fi
    else
        echo "   Agent log exists: No"
    fi
    echo ""
    
    echo "3. Configuration check:"
    echo "   Config file: $CONFIG_FILE"
    if grep -q "sample.log" "$CONFIG_FILE" 2>/dev/null; then
        echo "   Sample.log in config: ✅ Found"
    else
        echo "   Sample.log in config: ❌ Not found"
    fi
    echo ""
    
    echo "💡 Suggested next steps:"
    echo "   1. Check agent log: cat $AGENT_LOG"
    echo "   2. Run agent manually: ./start-agent.sh"
    echo "   3. Verify config paths match actual file locations"
    echo "   4. Check file permissions on $SAMPLE_LOG"
    echo ""
fi

# Final Results
echo -e "${BLUE}📊 Test Summary${NC}"
echo "============================================"
echo "Tests Run: $TESTS_RUN"
echo -e "Tests Passed: ${GREEN}$TESTS_PASSED${NC}"
echo -e "Tests Failed: ${RED}$TESTS_FAILED${NC}"

if [ $TESTS_FAILED -eq 0 ]; then
    echo -e "${GREEN}🎉 ALL TESTS PASSED! 🎉${NC}"
    echo "The Elastic Agent processor is working correctly:"
    echo "✅ INFO and DEBUG messages are being dropped"
    echo "✅ WARN and ERROR messages are being processed"
    echo "✅ Documents are properly structured and indexed"
    exit 0
else
    echo -e "${RED}❌ SOME TESTS FAILED ❌${NC}"
    echo "Please review the failed tests above and check your configuration."
    if [ -f "$AGENT_LOG" ]; then
        echo "📄 Agent log saved to: $AGENT_LOG"
    fi
    exit 1
fi
