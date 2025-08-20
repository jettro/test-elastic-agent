#!/bin/bash

# Quick helper script to query Elasticsearch for test results
# Usage: ./query-elastic.sh [command]
# Commands: count, info, warn, error, sample, all, delete

ES_HOST="http://localhost:9200"
ES_USER="elastic"
ES_PASS="yourStrongPassword"
ES_AUTH=$(echo -n "$ES_USER:$ES_PASS" | base64)
INDEX_NAME="logs-jettro.app-prod"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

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

case "${1:-count}" in
    "count")
        echo -e "${BLUE}📊 Document Count${NC}"
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count")
        echo "$response" | python3 -c "import sys, json; print(f'Total documents: {json.load(sys.stdin)[\"count\"]}')" 2>/dev/null || echo "Error getting count"
        ;;
    
    "infomsg")
        echo -e "${YELLOW}ℹ️  INFO Messages${NC}"
        query='{"query":{"bool":{"must":[{"match":{"message":"INFO"}}]}}}'
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count" "$query")
        echo "$response" | python3 -c "import sys, json; print(f'INFO messages: {json.load(sys.stdin)[\"count\"]}')" 2>/dev/null || echo "Error getting INFO count"
        ;;
    
    "debug")
        echo -e "${YELLOW}🐛 DEBUG Messages${NC}"
        query='{"query":{"bool":{"must":[{"match":{"message":"DEBUG"}}]}}}'
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count" "$query")
        echo "$response" | python3 -c "import sys, json; print(f'DEBUG messages: {json.load(sys.stdin)[\"count\"]}')" 2>/dev/null || echo "Error getting DEBUG count"
        ;;
    
    "warn")
        echo -e "${YELLOW}⚠️  WARN Messages${NC}"
        query='{"query":{"bool":{"must":[{"match":{"message":"WARN"}}]}}}'
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count" "$query")
        echo "$response" | python3 -c "import sys, json; print(f'WARN messages: {json.load(sys.stdin)[\"count\"]}')" 2>/dev/null || echo "Error getting WARN count"
        ;;
    
    "error")
        echo -e "${RED}❌ ERROR Messages${NC}"
        query='{"query":{"bool":{"must":[{"match":{"message":"ERROR"}}]}}}'
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count" "$query")
        echo "$response" | python3 -c "import sys, json; print(f'ERROR messages: {json.load(sys.stdin)[\"count\"]}')" 2>/dev/null || echo "Error getting ERROR count"
        ;;
    
    "sample")
        echo -e "${BLUE}📄 Sample Documents${NC}"
        query='{"size":3,"sort":[{"@timestamp":{"order":"desc"}}],"_source":["message","@timestamp"]}'
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_search" "$query")
        echo "$response" | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    hits = data['hits']['hits']
    for i, hit in enumerate(hits, 1):
        source = hit['_source']
        print(f'{i}. {source.get(\"@timestamp\", \"No timestamp\")} - {source.get(\"message\", \"No message\")}')
except Exception as e:
    print(f'Error parsing response: {e}')
" 2>/dev/null || echo "Error getting sample documents"
        ;;
    
    "all")
        echo -e "${BLUE}📊 Complete Summary${NC}"
        echo "===================="
        
        # Total count
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count")
        total=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['count'])" 2>/dev/null || echo "0")
        
        # INFO count
        query='{"query":{"bool":{"must":[{"match":{"message":"INFO"}}]}}}'
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count" "$query")
        info=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['count'])" 2>/dev/null || echo "0")
        
        # DEBUG count
        query='{"query":{"bool":{"must":[{"match":{"message":"DEBUG"}}]}}}'
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count" "$query")
        debug=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['count'])" 2>/dev/null || echo "0")
        
        # WARN count  
        query='{"query":{"bool":{"must":[{"match":{"message":"WARN"}}]}}}'
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count" "$query")
        warn=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['count'])" 2>/dev/null || echo "0")
        
        # ERROR count
        query='{"query":{"bool":{"must":[{"match":{"message":"ERROR"}}]}}}'
        response=$(call_elasticsearch "GET" "/$INDEX_NAME/_count" "$query")
        error=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['count'])" 2>/dev/null || echo "0")
        
        echo "Total documents: $total"
        echo "INFO messages:   $info"
        echo "DEBUG messages:  $debug"
        echo "WARN messages:   $warn" 
        echo "ERROR messages:  $error"
        echo ""
        
        dropped_total=$((info + debug))
        if [ "$dropped_total" -eq 0 ] && [ "$total" -gt 0 ]; then
            echo -e "${GREEN}✅ Test Result: PASSING${NC}"
            echo "   - INFO and DEBUG messages are being dropped correctly"
            echo "   - WARN/ERROR messages are being processed"
        elif [ "$total" -eq 0 ]; then
            echo -e "${YELLOW}⚠️  Test Result: NO DATA${NC}"
            echo "   - No documents found in index"
        else
            echo -e "${RED}❌ Test Result: FAILING${NC}"
            echo "   - INFO/DEBUG messages are NOT being dropped (INFO: $info, DEBUG: $debug found)"
        fi
        ;;
    
    "delete")
        echo -e "${RED}🗑️  Cleaning Data Stream${NC}"
        
        # Check data stream info first
        ds_info=$(call_elasticsearch "GET" "/_data_stream/$INDEX_NAME" 2>/dev/null)
        if echo "$ds_info" | grep -q "data_streams"; then
            backing_indices=$(echo "$ds_info" | python3 -c "import sys, json; ds=json.load(sys.stdin)['data_streams'][0]; print(f'Found {len(ds[\"indices\"])} backing indices: {\", \".join([idx[\"index_name\"] for idx in ds[\"indices\"]])}')") 2>/dev/null || echo "Could not parse data stream info"
            echo "   $backing_indices"
        fi
        
        # Use delete by query across all backing indices
        cleanup_query='{"query":{"match_all":{}}}'
        result=$(call_elasticsearch "POST" "/$INDEX_NAME/_delete_by_query?refresh=true&conflicts=proceed&timeout=30s" "$cleanup_query" 2>/dev/null)
        
        # Show deletion results
        if echo "$result" | grep -q "deleted"; then
            deleted_count=$(echo "$result" | python3 -c "import sys, json; print(json.load(sys.stdin).get('deleted', 0))" 2>/dev/null || echo "unknown")
            echo "   Deleted $deleted_count documents from data stream: $INDEX_NAME"
        else
            echo "   Data stream cleanup completed: $INDEX_NAME"
        fi
        ;;
    
    "refresh")
        echo -e "${BLUE}🔄 Refreshing Index${NC}"
        call_elasticsearch "POST" "/$INDEX_NAME/_refresh" >/dev/null
        echo "Index $INDEX_NAME refreshed"
        ;;
    
    "generate")
        echo -e "${BLUE}📝 Generating Fresh Test Data${NC}"
        
        # Function to generate test data (same as in test-agent.sh)
        generate_test_data() {
            local file="$1"
            local num_lines="${2:-25}"
            
            # Remove existing file
            rm -f "$file"
            
            # Arrays for random content
            local services=("checkout" "payment" "inventory" "user-service" "api-gateway" "auth" "notification")
            local actions=("processing request" "validating data" "updating database" "sending notification" "checking permissions" "loading config" "parsing input")
            local errors=("database timeout" "connection refused" "invalid input" "permission denied" "service unavailable" "rate limit exceeded")
            local debug_actions=("connection pool status" "cache hit ratio" "memory usage" "thread pool size" "parsing configuration" "initializing component" "validating parameters")
            
            # Generate entries
            for i in $(seq 1 $num_lines); do
                local minutes_ago=$((RANDOM % 60))
                local seconds_ago=$((RANDOM % 60))
                local timestamp=$(date -u -v-${minutes_ago}M -v-${seconds_ago}S '+%Y-%m-%dT%H:%M:%SZ')
                
                local service_idx=$((RANDOM % ${#services[@]}))
                local service="${services[$service_idx]}"
                local user_id=$((RANDOM % 100 + 1))
                local duration=$((RANDOM % 2000 + 50))
                
                # 40% INFO, 30% DEBUG, 20% WARN, 10% ERROR
                local rand=$((RANDOM % 100))
                if [ $rand -lt 40 ]; then
                    local action_idx=$((RANDOM % ${#actions[@]}))
                    local action="${actions[$action_idx]}"
                    echo "$timestamp INFO $action service=$service user.id=$user_id duration.ms=$duration" >> "$file"
                elif [ $rand -lt 70 ]; then
                    local debug_idx=$((RANDOM % ${#debug_actions[@]}))
                    local debug_action="${debug_actions[$debug_idx]}"
                    echo "$timestamp DEBUG $debug_action service=$service user.id=$user_id" >> "$file"
                elif [ $rand -lt 90 ]; then
                    echo "$timestamp WARN retrying operation after failure service=$service user.id=$user_id attempt=2" >> "$file"
                else
                    local error_idx=$((RANDOM % ${#errors[@]}))
                    local error="${errors[$error_idx]}"
                    echo "$timestamp ERROR $error service=$service user.id=$user_id duration.ms=$duration" >> "$file"
                fi
            done
        }
        
        # Generate the data
        sample_log="sample.log"
        num_entries="${2:-25}"
        generate_test_data "$sample_log" "$num_entries"
        
        # Show analysis
        info_count=$(grep -c " INFO " "$sample_log" || echo 0)
        debug_count=$(grep -c " DEBUG " "$sample_log" || echo 0)
        warn_count=$(grep -c " WARN " "$sample_log" || echo 0)
        error_count=$(grep -c " ERROR " "$sample_log" || echo 0)
        
        echo "Generated $num_entries log entries in $sample_log:"
        echo "  - INFO: $info_count (will be dropped)"
        echo "  - DEBUG: $debug_count (will be dropped)"
        echo "  - WARN: $warn_count (will be indexed)"
        echo "  - ERROR: $error_count (will be indexed)"
        echo "  - Expected in Elasticsearch: $((warn_count + error_count))"
        ;;
    
    "info")
        echo -e "${BLUE}📊 Data Stream Info${NC}"
        ds_info=$(call_elasticsearch "GET" "/_data_stream/$INDEX_NAME" 2>/dev/null)
        if echo "$ds_info" | grep -q "data_streams"; then
            echo "$ds_info" | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    ds = data['data_streams'][0]
    print(f'Data Stream: {ds[\"name\"]}')
    print(f'Generation: {ds[\"generation\"]}')
    print(f'Status: {ds[\"status\"]}')
    print(f'Template: {ds[\"template\"]}')
    print(f'Backing Indices ({len(ds[\"indices\"])}):') 
    for i, idx in enumerate(ds[\"indices\"], 1):
        print(f'  {i}. {idx[\"index_name\"]} (UUID: {idx[\"index_uuid\"]})')
except Exception as e:
    print(f'Error parsing data stream info: {e}')
" 2>/dev/null || echo "Error parsing data stream information"
        else
            echo "Data stream not found or error retrieving information"
        fi
        ;;
    
    *)
        echo "Usage: $0 [command]"
        echo ""
        echo "Commands:"
        echo "  count   - Show total document count"
        echo "  infomsg - Count INFO messages"
        echo "  debug   - Count DEBUG messages"
        echo "  warn    - Count WARN messages" 
        echo "  error   - Count ERROR messages"
        echo "  sample  - Show sample documents"
        echo "  all     - Show complete summary with test result"
        echo "  info     - Show data stream information"
        echo "  generate - Generate fresh test data (optionally specify count)"
        echo "  delete   - Clean test data from data stream"
        echo "  refresh  - Refresh the index"
        echo ""
        echo "Examples:"
        echo "  $0 all          # Show complete summary"
        echo "  $0 generate 50  # Generate 50 log entries"
        echo "  $0 sample       # Show sample documents"
        echo "  $0 delete       # Clean up test data"
        ;;
esac
