# Elastic Agent Processor Test Suite

A comprehensive testing framework for validating Elastic Agent processor configurations, specifically designed to test event filtering and dropping functionality.

## 🎯 Overview

This project provides automated testing capabilities for Elastic Agent configurations that use processors to filter and drop events. The primary focus is on testing processors that should drop events based on certain conditions (e.g., dropping INFO level log messages while allowing WARN and ERROR messages through).

### Key Features

- ✅ **Automated Testing**: Complete test suite that validates processor functionality
- ✅ **Dynamic Test Data**: Generates fresh, realistic log data for each test run
- ✅ **Data Stream Safe**: Properly handles Elasticsearch data streams and rollover scenarios
- ✅ **Comprehensive Validation**: Tests document counts, content filtering, and data structure
- ✅ **Enhanced Diagnostics**: Detailed troubleshooting when tests fail
- ✅ **Easy Debugging**: Helper scripts for manual inspection and troubleshooting
- ✅ **Color-coded Output**: Clear, readable test results with pass/fail indicators
- ✅ **Production Ready**: Safe cleanup operations that preserve data stream integrity

## 📁 Project Structure

```
elastic-agent-test/
├── README.md                     # This file
├── elastic-agent.yml            # Agent configuration with processor rules
├── sample.log                   # Test data with various log levels (auto-generated)
├── start-agent.sh              # Manual agent startup script
├── test-agent.sh               # Main automated test suite
├── query-elastic.sh            # Helper script for Elasticsearch queries
├── call_elastic.http           # HTTP requests for manual testing
├── .env.example                # Example environment variables for Docker
├── .gitignore                  # Git ignore patterns
├── docker/
│   └── docker-compose.yml      # Docker Compose configuration for Elasticsearch
└── elastic-agent-9.1.2-darwin-aarch64/  # Elastic Agent binary
```

## 🚀 Quick Start

### Option 1: Using Docker (Recommended)

The easiest way to run Elasticsearch for testing:

#### Prerequisites
- **Docker** and **Docker Compose**
- **Python 3** (for JSON parsing)
- **curl** (for API calls)
- **bash/zsh** shell

#### Docker Setup

1. **Configure Environment Variables**:
   ```bash
   # Copy the example environment file
   cp .env.example .env
   
   # Edit .env and set your password
   # ELASTIC_PASSWORD=yourStrongPassword123
   ```

2. **Start Elasticsearch**:
   ```bash
   cd docker
   docker-compose up -d
   ```

3. **Wait for Elasticsearch to be ready** (about 30-60 seconds):
   ```bash
   # Check if Elasticsearch is healthy
   docker-compose logs es01
   
   # Test connectivity
   curl -u elastic:yourStrongPassword123 http://localhost:9200
   ```

4. **Update test scripts** with your password:
   ```bash
   # In test-agent.sh and query-elastic.sh, update:
   ES_PASS="yourStrongPassword123"
   ```

#### Docker Management

```bash
# Start Elasticsearch
cd docker && docker-compose up -d

# View logs
docker-compose logs -f es01

# Stop Elasticsearch
docker-compose down

# Stop and remove data (clean slate)
docker-compose down -v

# Check status
docker-compose ps
```

### Option 2: Using Local Elasticsearch

#### Prerequisites
- **Elasticsearch** running on `localhost:9200`
- **Python 3** (for JSON parsing)
- **curl** (for API calls)
- **bash/zsh** shell

### Configuration

Update the credentials in both test scripts:

```bash
# In test-agent.sh and query-elastic.sh
ES_USER="elastic"
ES_PASS="yourStrongPassword"
```

### Running Tests

1. **Full Automated Test**:
   ```bash
   ./test-agent.sh
   ```

2. **Quick Status Check**:
   ```bash
   ./query-elastic.sh all
   ```

3. **Manual Agent Run** (for development):
   ```bash
   ./start-agent.sh
   ```

## 🧪 Test Suite Details

### Main Test Script (`test-agent.sh`)

The automated test suite performs the following validations:

#### Test 1: Environment Setup
- ✅ Validates Elastic Agent availability
- ✅ Checks configuration file presence
- ✅ Verifies Elasticsearch connectivity

#### Test 2: Fresh Test Data Generation
- 📝 Generates 25 new random log entries for each test run
- 🎲 Creates realistic log data with random timestamps, services, and content
- 📊 Analyzes generated data for expected message distribution (60% INFO, 20% WARN, 20% ERROR)
- 🎯 Sets test expectations based on actual generated content

#### Test 3: Environment Cleanup
- 🧹 Safely removes existing test data from data stream
- 🔄 Handles rollover scenarios with multiple backing indices
- ⚡ Uses `_delete_by_query` API for data stream safety

#### Test 4: Agent Execution
- 🚀 Runs Elastic Agent for 30 seconds (5s startup + 25s processing)
- 📝 Processes sample log data through configured processors
- 📊 Monitors agent startup and file detection
- 📝 Captures agent logs for debugging
- 🛑 Gracefully terminates agent after test period

#### Test 5: Data Indexing
- ⏳ Waits for Elasticsearch indexing to complete
- 🔄 Refreshes data stream for immediate search availability
- 📊 Prepares data for validation queries

#### Test 6: Result Validation
- 🔍 **INFO Message Dropping**: Validates 0 INFO messages in Elasticsearch
- ✅ **WARN/ERROR Processing**: Confirms non-INFO messages are indexed
- 📊 **Document Count Validation**: Verifies total counts match expectations

#### Test 7: Document Structure
- 🏗️ Validates document fields (`message`, `@timestamp`, `data_stream`)
- 📄 Displays sample document for manual inspection
- ✅ Confirms proper data stream metadata

### Sample Test Output

```
🧪 Elastic Agent Processor Test Suite
============================================
Testing: Drop processor for INFO messages
Index: logs-jettro.app-prod

📋 Test 1: Environment Setup
✅ PASS: Elastic Agent availability
   Found at: /path/to/elastic-agent
✅ PASS: Configuration file
   Found: /path/to/elastic-agent.yml
✅ Elasticsearch is available

📋 Test 2: Fresh Test Data Generation
📝 Generating 25 fresh log entries...
   Generated 25 log entries in sample.log
   Generated data analysis: INFO:15 WARN:5 ERROR:5
✅ PASS: Test data generation
   Generated 25 log entries: 10 should reach Elasticsearch (WARN: 5, ERROR: 5). INFO should be dropped: 15

📋 Test 6: Result Validation
   Elasticsearch Results:
   - Total documents: 36
   - INFO messages: 0
   - WARN messages: 2
   - ERROR messages: 34

✅ PASS: INFO message dropping
   All INFO messages were dropped (0 found)
✅ PASS: WARN/ERROR message processing
   Found 36 non-INFO messages (WARN: 2, ERROR: 34)
✅ PASS: Total document count validation
   Total matches non-INFO count (36 = 36)

📊 Test Summary
============================================
Tests Run: 10
Tests Passed: 10
Tests Failed: 0
🎉 ALL TESTS PASSED! 🎉
```

## 🔧 Helper Script (`query-elastic.sh`)

Quick utility for manual testing and debugging:

### Available Commands

```bash
# Document counts
./query-elastic.sh count     # Total documents
./query-elastic.sh infomsg   # INFO message count
./query-elastic.sh warn      # WARN message count
./query-elastic.sh error     # ERROR message count

# Data inspection
./query-elastic.sh sample    # Show recent documents
./query-elastic.sh all       # Complete summary + test result
./query-elastic.sh info      # Data stream structure

# Test data generation
./query-elastic.sh generate     # Generate 25 fresh log entries
./query-elastic.sh generate 50  # Generate 50 fresh log entries

# Maintenance
./query-elastic.sh delete    # Clean test data
./query-elastic.sh refresh   # Refresh data stream
```

### Example Helper Output

```bash
$ ./query-elastic.sh all
📊 Complete Summary
====================
Total documents: 36
INFO messages:   0
WARN messages:   2
ERROR messages:  34

✅ Test Result: PASSING
   - INFO messages are being dropped correctly
   - WARN/ERROR messages are being processed
```

## ⚙️ Configuration

### Elastic Agent Configuration (`elastic-agent.yml`)

The test configuration includes:

```yaml
inputs:
  - id: sample-logs
    type: filestream
    data_stream.type: logs
    data_stream.dataset: jettro.app
    data_stream.namespace: prod
    paths:
      - /path/to/sample.log
    processors:
      - drop_event:
          when:
            contains:
              message: "INFO"

outputs:
  default:
    type: elasticsearch
    hosts: [ "http://localhost:9200" ]
    username: "elastic"
    password: "yourStrongPassword"
```

### Dynamic Test Data Generation

The test suite automatically generates fresh test data for each run to ensure reliable testing:

#### Generated Log Format
```
2025-08-19T11:23:15Z INFO processing request service=checkout user.id=42 duration.ms=1250
2025-08-19T11:45:32Z WARN retrying operation after failure service=payment user.id=17 attempt=2  
2025-08-19T12:01:08Z ERROR database timeout service=inventory user.id=93 duration.ms=1890
```

#### Content Variety
- **Services**: checkout, payment, inventory, user-service, api-gateway, auth, notification
- **Actions**: processing request, validating data, updating database, sending notification, etc.
- **Errors**: database timeout, connection refused, permission denied, rate limit exceeded, etc.
- **Distribution**: 60% INFO (dropped), 20% WARN (indexed), 20% ERROR (indexed)

#### Why Dynamic Generation?
- ✅ **Fresh Data**: Filestream only processes new lines, so each test gets new content
- ✅ **Realistic**: Varied content that mimics real application logs
- ✅ **Predictable**: Known distribution allows accurate test validation
- ✅ **Flexible**: Easy to adjust log count or content distribution

### Test Data (`sample.log`)

**Note**: This file is automatically regenerated for each test run.

The generated sample log contains:
- **INFO messages**: Should be dropped by the processor
- **WARN messages**: Should reach Elasticsearch  
- **ERROR messages**: Should reach Elasticsearch

## 🛡️ Data Stream Safety

This test suite is designed to work safely with Elasticsearch data streams:

### Rollover Support
- ✅ **Multiple Backing Indices**: Handles data streams with rollover
- ✅ **Safe Cleanup**: Uses `_delete_by_query` instead of index deletion
- ✅ **Structure Preservation**: Maintains data stream metadata and policies
- ✅ **Atomic Operations**: Ensures consistency across all backing indices

### Example Rollover Scenario
```
Data Stream: logs-jettro.app-prod
Generation: 2
Backing Indices (2):
  1. .ds-logs-jettro.app-prod-2024.08.19-000001
  2. .ds-logs-jettro.app-prod-2024.08.19-000002
```

The cleanup operation works across all backing indices automatically.

## 🐛 Troubleshooting

### Common Issues

1. **Agent Not Found**:
   ```
   ❌ FAIL: Elastic Agent availability
   ```
   - Ensure the `elastic-agent-9.1.2-darwin-aarch64` directory exists
   - Check that the agent binary has execute permissions

2. **Elasticsearch Connection**:
   ```
   ❌ Elasticsearch is not available after 60 seconds
   ```
   - Verify Elasticsearch is running on `localhost:9200`
   - Check credentials in the configuration
   - Test connection: `curl -u elastic:password localhost:9200`

3. **No Test Data**:
   ```
   ⚠️  Test Result: NO DATA
   ```
   - Check that `sample.log` exists and has content
   - Verify the file path in `elastic-agent.yml`
   - Run the agent manually to see error messages

4. **Tests Failing**:
   ```
   ❌ Test Result: FAILING
   ```
   - Use `./query-elastic.sh sample` to inspect actual data
   - Check processor configuration in `elastic-agent.yml`
   - Verify the `contains` condition matches your log format

### Enhanced Diagnostics

When tests fail, the test script automatically provides detailed diagnostics:

#### Automatic Diagnostic Section
If no documents are found in Elasticsearch, the test script will show:
- **Sample log file status**: File existence, size, and content
- **Agent log analysis**: Startup messages, filestream activity, file monitoring
- **Configuration validation**: Path verification and config checks
- **Suggested next steps**: Specific troubleshooting commands

#### Manual Diagnostic Commands

```bash
# Check data stream structure and rollover status
./query-elastic.sh info

# See what's actually indexed in Elasticsearch
./query-elastic.sh sample

# Generate fresh test data manually
./query-elastic.sh generate

# Run agent manually with full output
./start-agent.sh

# View agent logs from automated test
cat agent-output.log

# Clean and retry full test
./query-elastic.sh delete
./test-agent.sh
```

#### Agent Log Analysis

The test script captures agent output to `agent-output.log`. Key things to look for:
```bash
# Check for filestream activity
grep -i "filestream" agent-output.log

# Look for file monitoring
grep -i "sample.log" agent-output.log

# Check for errors
grep -i "error\|failed\|exception" agent-output.log

# Check if data is being sent to Elasticsearch (critical!)
grep "doBulkRequest" agent-output.log

# View startup sequence
head -20 agent-output.log
```

## 📊 Customization

### Testing Different Processors

To test different processor configurations:

1. **Update `elastic-agent.yml`**:
   ```yaml
   processors:
     - drop_event:
         when:
           equals:
             log.level: "debug"  # Drop debug messages
   ```

2. **Modify test expectations** in `test-agent.sh`:
   ```bash
   # Update the analyze_log_file function
   local debug_count=$(grep -c " DEBUG " "$file" || echo 0)
   ```

3. **Update sample data** in `sample.log`:
   ```
   2025-08-19T12:00:00Z DEBUG This should be dropped
   2025-08-19T12:00:01Z INFO This should be kept
   ```

### Different Data Streams

To test against a different data stream:

1. **Update configuration**:
   ```bash
   # In both test scripts
   INDEX_NAME="logs-myapp-prod"
   ```

2. **Update agent configuration**:
   ```yaml
   data_stream.dataset: myapp
   data_stream.namespace: prod
   ```

## 🐳 Docker Setup Details

For users who prefer containerized Elasticsearch, this project includes a Docker Compose configuration that provides a production-like testing environment.

### Docker Compose Configuration

The `docker/docker-compose.yml` file provides:

- **Elasticsearch 8.19.1** (configurable via `STACK_VERSION`)
- **Single-node cluster** optimized for testing
- **Security enabled** with basic authentication
- **Persistent data storage** via Docker volumes
- **Health checks** to ensure readiness
- **Memory-mapped I/O optimizations** for performance

### Environment Variables

The Docker setup uses environment variables for configuration:

| Variable | Default | Description |
|----------|---------|-------------|
| `ELASTIC_PASSWORD` | `changeme` | **Required**: Password for the `elastic` user |
| `STACK_VERSION` | `8.19.1` | Elasticsearch version to use |
| `ES_JAVA_OPTS` | `-Xms1g -Xmx1g` | Java heap size (adjust for your system) |

### Security Best Practices

1. **Never commit `.env` files** - The `.gitignore` already excludes them
2. **Use strong passwords** - Avoid the default `changeme` password
3. **Rotate passwords regularly** - Especially for long-running test environments
4. **Limit network exposure** - The Docker setup only binds to localhost

### Docker Compose Services

#### Elasticsearch Service (`es01`)
- **Image**: `docker.elastic.co/elasticsearch/elasticsearch:8.19.1`
- **Container Name**: `es01-8-19`
- **Ports**: `9200` (REST API), `9300` (transport)
- **Health Check**: Validates cluster status every 20 seconds
- **Volumes**: Persistent data storage in `esdata` volume

### Alternative Docker Workflows

#### Using Environment Variables Directly

Instead of a `.env` file, you can export the password:

```bash
# Export the password (recommended for CI/CD)
export ELASTIC_PASSWORD="mySecurePassword123"
cd docker
docker-compose up -d
```

#### One-time Password Setup

```bash
# Set password for current session only
ELASTIC_PASSWORD="mySecurePassword123" docker-compose up -d
```

#### Custom Stack Version

```bash
# Use a different Elasticsearch version
export STACK_VERSION="8.18.0"
export ELASTIC_PASSWORD="mySecurePassword123"
docker-compose up -d
```

### Docker Troubleshooting

#### Common Docker Issues

1. **Container won't start**:
   ```bash
   # Check container logs
   docker-compose logs es01
   
   # Ensure password is set
   echo $ELASTIC_PASSWORD
   ```

2. **Out of memory errors**:
   ```bash
   # Reduce heap size for systems with limited RAM
   export ES_JAVA_OPTS="-Xms512m -Xmx512m"
   docker-compose up -d
   ```

3. **Permission denied on data directory**:
   ```bash
   # Reset Docker volume
   docker-compose down -v
   docker-compose up -d
   ```

4. **Port conflicts**:
   ```bash
   # Check if port 9200 is already in use
   lsof -i :9200
   
   # Stop conflicting services or modify docker-compose.yml ports
   ```

#### Health Check Status

```bash
# Monitor health check status
docker-compose ps

# View detailed health check logs
docker-compose logs es01 | grep health

# Manual health check
curl -u elastic:$ELASTIC_PASSWORD http://localhost:9200/_cluster/health?pretty
```

### Performance Tuning

For optimal testing performance, consider these adjustments:

#### Memory Settings
```bash
# For systems with 8GB+ RAM
export ES_JAVA_OPTS="-Xms2g -Xmx2g"

# For systems with 4GB RAM
export ES_JAVA_OPTS="-Xms512m -Xmx1g"
```

#### Disable Unnecessary Features
The Docker configuration already optimizes for testing by:
- Disabling GeoIP downloader (`ingest.geoip.downloader.enabled=false`)
- Running single-node mode (`discovery.type=single-node`)
- Setting optimal ulimits for file handles and memory

## 🤝 Contributing

When contributing to this project:

1. **Test Safety**: Ensure all operations are safe for data streams
2. **Error Handling**: Add proper error handling for new features
3. **Documentation**: Update this README for new functionality
4. **Backwards Compatibility**: Maintain compatibility with existing configurations
5. **Docker Compatibility**: Test changes with both Docker and local Elasticsearch setups

## 📝 License

This project is intended for testing and development purposes. Please ensure you comply with Elastic's licensing terms when using Elastic Agent and Elasticsearch.

---

**Happy Testing! 🎉**

For questions or issues, please check the troubleshooting section above or review the test output for detailed error information.
