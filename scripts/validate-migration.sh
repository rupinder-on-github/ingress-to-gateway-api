#!/bin/bash
set -euo pipefail

# Validation script for Gateway API migration
# Tests both NGINX Ingress and Gateway API endpoints in parallel

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuration
NGINX_INGRESS_HOST="${NGINX_INGRESS_HOST:-}"
GATEWAY_API_HOST="${GATEWAY_API_HOST:-}"
TIMEOUT=10
TEST_RESULTS=()

print_header() {
    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
}

print_status() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

# Get LoadBalancer endpoints
get_nginx_endpoint() {
    kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo ""
}

get_gateway_endpoint() {
    kubectl get svc -n nginx-gateway nginx-gateway-fabric -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo ""
}

# Test endpoint with various checks
test_endpoint() {
    local name=$1
    local host=$2
    local path=$3
    local expected_status=$4
    local additional_checks=$5
    
    echo ""
    echo -e "${YELLOW}Testing: ${name}${NC}"
    echo "  URL: https://${host}${path}"
    
    local response_code
    local response_headers
    local response_body
    local response_time
    
    # Make request
    local start_time=$(date +%s%N)
    response_code=$(curl -k -s -o /tmp/response_body.txt -w "%{http_code}" \
        --max-time ${TIMEOUT} \
        -H "Host: ${host}" \
        -D /tmp/response_headers.txt \
        "https://${host}${path}" 2>/dev/null || echo "000")
    local end_time=$(date +%s%N)
    response_time=$(( (end_time - start_time) / 1000000 ))
    
    response_headers=$(cat /tmp/response_headers.txt 2>/dev/null || echo "")
    response_body=$(cat /tmp/response_body.txt 2>/dev/null || echo "")
    
    # Check status code
    if [ "${response_code}" = "${expected_status}" ]; then
        print_status "Status code: ${response_code} (expected: ${expected_status})"
    else
        print_error "Status code: ${response_code} (expected: ${expected_status})"
        TEST_RESULTS+=("FAIL: ${name} - Status code mismatch")
        return 1
    fi
    
    # Check response time
    if [ ${response_time} -lt 5000 ]; then
        print_status "Response time: ${response_time}ms"
    elif [ ${response_time} -lt 10000 ]; then
        print_warning "Response time: ${response_time}ms (slower than expected)"
    else
        print_error "Response time: ${response_time}ms (too slow)"
    fi
    
    # Additional checks
    if [ -n "${additional_checks}" ]; then
        case "${additional_checks}" in
            cors)
                if echo "${response_headers}" | grep -qi "access-control-allow-origin"; then
                    print_status "CORS headers present"
                else
                    print_error "CORS headers missing"
                    TEST_RESULTS+=("FAIL: ${name} - CORS headers missing")
                    return 1
                fi
                ;;
            redirect)
                if echo "${response_headers}" | grep -qi "location:"; then
                    local location=$(echo "${response_headers}" | grep -i "location:" | cut -d' ' -f2)
                    print_status "Redirect to: ${location}"
                else
                    print_error "Redirect header missing"
                    TEST_RESULTS+=("FAIL: ${name} - Redirect missing")
                    return 1
                fi
                ;;
            ssl)
                # Check SSL/TLS
                if echo | openssl s_client -connect "${host}:443" -servername "${host}" 2>/dev/null | grep -q "Verify return code: 0"; then
                    print_status "SSL certificate valid"
                else
                    print_warning "SSL certificate validation failed (may be self-signed)"
                fi
                ;;
        esac
    fi
    
    TEST_RESULTS+=("PASS: ${name}")
    return 0
}

# Compare responses between NGINX and Gateway API
compare_responses() {
    local path=$1
    local hostname=$2
    
    print_header "Comparing NGINX Ingress vs Gateway API: ${path}"
    
    if [ -z "${NGINX_INGRESS_HOST}" ]; then
        NGINX_INGRESS_HOST=$(get_nginx_endpoint)
    fi
    
    if [ -z "${GATEWAY_API_HOST}" ]; then
        GATEWAY_API_HOST=$(get_gateway_endpoint)
    fi
    
    if [ -z "${NGINX_INGRESS_HOST}" ] || [ -z "${GATEWAY_API_HOST}" ]; then
        print_error "Could not determine LoadBalancer endpoints"
        echo "  NGINX: ${NGINX_INGRESS_HOST:-not found}"
        echo "  Gateway: ${GATEWAY_API_HOST:-not found}"
        return 1
    fi
    
    # Test NGINX Ingress
    echo -e "\n${BLUE}Testing NGINX Ingress:${NC}"
    local nginx_code=$(curl -k -s -o /tmp/nginx_response.txt -w "%{http_code}" \
        --max-time ${TIMEOUT} \
        -H "Host: ${hostname}" \
        "https://${NGINX_INGRESS_HOST}${path}" 2>/dev/null || echo "000")
    echo "  Status: ${nginx_code}"
    
    # Test Gateway API
    echo -e "\n${BLUE}Testing Gateway API:${NC}"
    local gateway_code=$(curl -k -s -o /tmp/gateway_response.txt -w "%{http_code}" \
        --max-time ${TIMEOUT} \
        -H "Host: ${hostname}" \
        "https://${GATEWAY_API_HOST}${path}" 2>/dev/null || echo "000")
    echo "  Status: ${gateway_code}"
    
    # Compare
    if [ "${nginx_code}" = "${gateway_code}" ]; then
        print_status "Status codes match: ${nginx_code}"
    else
        print_error "Status codes differ: NGINX=${nginx_code}, Gateway=${gateway_code}"
    fi
    
    # Compare response bodies
    if diff -q /tmp/nginx_response.txt /tmp/gateway_response.txt >/dev/null 2>&1; then
        print_status "Response bodies match"
    else
        print_warning "Response bodies differ"
        echo "  Run 'diff /tmp/nginx_response.txt /tmp/gateway_response.txt' for details"
    fi
}

# Test header size handling
test_large_headers() {
    local host=$1
    local endpoint=$2
    
    print_header "Testing Large Header Support"
    
    # Generate a large header (64KB)
    local large_value=$(head -c 65536 /dev/urandom | base64 | tr -d '\n')
    
    local response_code=$(curl -k -s -o /dev/null -w "%{http_code}" \
        --max-time ${TIMEOUT} \
        -H "Host: ${host}" \
        -H "X-Large-Header: ${large_value}" \
        "https://${endpoint}/health" 2>/dev/null || echo "000")
    
    if [ "${response_code}" = "200" ] || [ "${response_code}" = "404" ]; then
        print_status "Large headers handled successfully (${response_code})"
    elif [ "${response_code}" = "431" ]; then
        print_error "Request header too large (431)"
        echo "  This indicates buffer size configuration may need adjustment"
    else
        print_warning "Unexpected response: ${response_code}"
    fi
}

# Test CORS functionality
test_cors() {
    local host=$1
    local endpoint=$2
    local path=$3
    
    print_header "Testing CORS Configuration"
    
    # Test OPTIONS preflight
    local response=$(curl -k -s -D - -o /dev/null \
        --max-time ${TIMEOUT} \
        -X OPTIONS \
        -H "Host: ${host}" \
        -H "Origin: https://merchantfraud-fesp-uk.finfis.com" \
        -H "Access-Control-Request-Method: POST" \
        -H "Access-Control-Request-Headers: Authorization, Content-Type" \
        "https://${endpoint}${path}" 2>/dev/null)
    
    local status=$(echo "${response}" | head -1 | awk '{print $2}')
    echo "  OPTIONS response: ${status}"
    
    if echo "${response}" | grep -qi "access-control-allow-origin"; then
        local origin=$(echo "${response}" | grep -i "access-control-allow-origin" | cut -d':' -f2- | tr -d '\r\n ')
        print_status "CORS Allow-Origin: ${origin}"
    else
        print_error "CORS Allow-Origin header missing"
    fi
    
    if echo "${response}" | grep -qi "access-control-allow-methods"; then
        local methods=$(echo "${response}" | grep -i "access-control-allow-methods" | cut -d':' -f2- | tr -d '\r\n ')
        print_status "CORS Allow-Methods: ${methods}"
    else
        print_error "CORS Allow-Methods header missing"
    fi
    
    if echo "${response}" | grep -qi "access-control-allow-headers"; then
        local headers=$(echo "${response}" | grep -i "access-control-allow-headers" | cut -d':' -f2- | tr -d '\r\n ')
        print_status "CORS Allow-Headers: ${headers}"
    else
        print_error "CORS Allow-Headers header missing"
    fi
}

# Health check for both systems
health_check() {
    print_header "System Health Check"
    
    # Check NGINX Ingress Controller
    echo -e "\n${BLUE}NGINX Ingress Controller:${NC}"
    local nginx_pods=$(kubectl get pods -n ingress-nginx -l app.kubernetes.io/component=controller --no-headers 2>/dev/null | wc -l)
    local nginx_ready=$(kubectl get pods -n ingress-nginx -l app.kubernetes.io/component=controller --no-headers 2>/dev/null | grep -c "Running" || echo 0)
    echo "  Pods: ${nginx_ready}/${nginx_pods} ready"
    
    if [ ${nginx_ready} -gt 0 ]; then
        print_status "NGINX Ingress is healthy"
    else
        print_error "NGINX Ingress is not healthy"
    fi
    
    # Check Gateway API
    echo -e "\n${BLUE}Gateway API Controller:${NC}"
    local gateway_pods=$(kubectl get pods -n nginx-gateway -l app.kubernetes.io/name=nginx-gateway-fabric --no-headers 2>/dev/null | wc -l)
    local gateway_ready=$(kubectl get pods -n nginx-gateway -l app.kubernetes.io/name=nginx-gateway-fabric --no-headers 2>/dev/null | grep -c "Running" || echo 0)
    echo "  Pods: ${gateway_ready}/${gateway_pods} ready"
    
    if [ ${gateway_ready} -gt 0 ]; then
        print_status "Gateway API Controller is healthy"
    else
        print_error "Gateway API Controller is not healthy"
    fi
    
    # Check Gateway resource
    echo -e "\n${BLUE}Gateway Resources:${NC}"
    kubectl get gateway -A --no-headers 2>/dev/null | while read ns name status age; do
        echo "  ${ns}/${name}: ${status}"
        if echo "${status}" | grep -qi "accepted"; then
            print_status "Gateway ${name} is accepted"
        else
            print_warning "Gateway ${name} status: ${status}"
        fi
    done
    
    # Check HTTPRoute resources
    echo -e "\n${BLUE}HTTPRoute Resources:${NC}"
    local httproutes=$(kubectl get httproute -A --no-headers 2>/dev/null | wc -l || echo 0)
    echo "  Total HTTPRoutes: ${httproutes}"
    if [ ${httproutes} -gt 0 ]; then
        kubectl get httproute -A --no-headers | while read ns name status age; do
            echo "  ${ns}/${name}"
        done
    fi
}

# Run comprehensive test suite
run_test_suite() {
    print_header "Gateway API Migration Validation Suite"
    
    # Health check
    health_check
    
    # Get endpoints
    if [ -z "${NGINX_INGRESS_HOST}" ]; then
        NGINX_INGRESS_HOST=$(get_nginx_endpoint)
    fi
    
    if [ -z "${GATEWAY_API_HOST}" ]; then
        GATEWAY_API_HOST=$(get_gateway_endpoint)
    fi
    
    if [ -z "${GATEWAY_API_HOST}" ]; then
        print_error "Gateway API endpoint not available yet"
        print_warning "Skipping endpoint tests"
    else
        echo ""
        echo "Endpoints:"
        echo "  NGINX Ingress: ${NGINX_INGRESS_HOST:-N/A}"
        echo "  Gateway API: ${GATEWAY_API_HOST}"
        
        # Test Dashboard
        compare_responses "/dashboard/" "dashboard.finfis.com"
        
        # Test Merchant Fraud services
        compare_responses "/api/boarding/health" "merchantfraud-fesp-uk.finfis.com"
        compare_responses "/enrollment" "merchantfraud-fesp-uk.finfis.com"
        compare_responses "/api/apikey/health" "merchantfraud-fesp-uk.finfis.com"
        
        # Test CORS
        test_cors "merchantfraud-fesp-uk.finfis.com" "${GATEWAY_API_HOST}" "/api/boarding"
        
        # Test large headers
        test_large_headers "merchantfraud-fesp-uk.finfis.com" "${GATEWAY_API_HOST}"
    fi
    
    # Summary
    print_header "Test Summary"
    local total=${#TEST_RESULTS[@]}
    local passed=$(printf '%s\n' "${TEST_RESULTS[@]}" | grep -c "^PASS" || echo 0)
    local failed=$(printf '%s\n' "${TEST_RESULTS[@]}" | grep -c "^FAIL" || echo 0)
    
    echo "Total tests: ${total}"
    echo "Passed: ${passed}"
    echo "Failed: ${failed}"
    
    if [ ${failed} -eq 0 ]; then
        print_status "All tests passed!"
        return 0
    else
        print_error "Some tests failed"
        echo ""
        echo "Failed tests:"
        printf '%s\n' "${TEST_RESULTS[@]}" | grep "^FAIL"
        return 1
    fi
}

# Main
main() {
    case "${1:-}" in
        health)
            health_check
            ;;
        compare)
            if [ $# -lt 3 ]; then
                print_error "Usage: $0 compare <path> <hostname>"
                exit 1
            fi
            compare_responses "$2" "$3"
            ;;
        cors)
            if [ $# -lt 4 ]; then
                print_error "Usage: $0 cors <hostname> <endpoint> <path>"
                exit 1
            fi
            test_cors "$2" "$3" "$4"
            ;;
        headers)
            if [ $# -lt 3 ]; then
                print_error "Usage: $0 headers <hostname> <endpoint>"
                exit 1
            fi
            test_large_headers "$2" "$3"
            ;;
        full|suite)
            run_test_suite
            ;;
        *)
            echo "Usage: $0 {health|compare|cors|headers|full}"
            echo ""
            echo "Commands:"
            echo "  health                              - Check system health"
            echo "  compare <path> <hostname>           - Compare NGINX vs Gateway API"
            echo "  cors <hostname> <endpoint> <path>   - Test CORS configuration"
            echo "  headers <hostname> <endpoint>       - Test large header support"
            echo "  full                                - Run full test suite"
            exit 1
            ;;
    esac
}

main "$@"
