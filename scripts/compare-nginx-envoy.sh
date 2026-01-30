#!/bin/bash
set -euo pipefail

# Script to compare NGINX Ingress vs Envoy Gateway
# Tests both implementations and compares responses, performance, and behavior

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuration
NGINX_HOST="${NGINX_HOST:-dashboard.finfis.com}"
ENVOY_HOST="${ENVOY_HOST:-dashboard-envoy-test.finfis.com}"
NGINX_API_HOST="${NGINX_API_HOST:-merchantfraud-fesp-uk.finfis.com}"
ENVOY_API_HOST="${ENVOY_API_HOST:-merchantfraud-envoy-test.finfis.com}"
TIMEOUT=10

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

print_info() {
    echo -e "${BLUE}[i]${NC} $1"
}

# Test a single endpoint
test_endpoint() {
    local impl=$1
    local host=$2
    local path=$3
    local method=${4:-GET}
    local headers=${5:-}
    
    echo ""
    echo -e "${YELLOW}Testing ${impl}: ${host}${path}${NC}"
    
    local cmd="curl -k -s -o /tmp/response_${impl}.txt -w '%{http_code}|%{time_total}|%{size_download}' --max-time ${TIMEOUT} -X ${method}"
    
    if [ -n "${headers}" ]; then
        cmd="${cmd} ${headers}"
    fi
    
    cmd="${cmd} -D /tmp/headers_${impl}.txt https://${host}${path}"
    
    local result=$(eval ${cmd} 2>/dev/null || echo "000|0|0")
    
    IFS='|' read -r status_code time_total size_download <<< "$result"
    
    echo "  Status: ${status_code}"
    echo "  Time: ${time_total}s"
    echo "  Size: ${size_download} bytes"
    
    # Return status code for comparison
    echo "${status_code}|${time_total}|${size_download}"
}

# Compare two implementations
compare_endpoints() {
    local path=$1
    local nginx_host=$2
    local envoy_host=$3
    local method=${4:-GET}
    local headers=${5:-}
    
    print_header "Comparing: ${path}"
    
    nginx_result=$(test_endpoint "NGINX" "${nginx_host}" "${path}" "${method}" "${headers}")
    envoy_result=$(test_endpoint "Envoy" "${envoy_host}" "${path}" "${method}" "${headers}")
    
    IFS='|' read -r nginx_status nginx_time nginx_size <<< "$nginx_result"
    IFS='|' read -r envoy_status envoy_time envoy_size <<< "$envoy_result"
    
    echo ""
    echo "Comparison:"
    
    # Compare status codes
    if [ "${nginx_status}" = "${envoy_status}" ]; then
        print_status "Status codes match: ${nginx_status}"
    else
        print_error "Status codes differ: NGINX=${nginx_status}, Envoy=${envoy_status}"
    fi
    
    # Compare response sizes
    if [ "${nginx_size}" = "${envoy_size}" ]; then
        print_status "Response sizes match: ${nginx_size} bytes"
    else
        print_warning "Response sizes differ: NGINX=${nginx_size}B, Envoy=${envoy_size}B"
    fi
    
    # Compare response times
    time_diff=$(echo "${nginx_time} - ${envoy_time}" | bc -l 2>/dev/null || echo "0")
    echo "  Time difference: ${time_diff}s (negative means Envoy is faster)"
    
    # Compare response bodies
    if diff -q /tmp/response_NGINX.txt /tmp/response_Envoy.txt >/dev/null 2>&1; then
        print_status "Response bodies match"
    else
        print_warning "Response bodies differ"
        echo "  Run: diff /tmp/response_NGINX.txt /tmp/response_Envoy.txt"
    fi
}

# Test CORS
test_cors() {
    local nginx_host=$1
    local envoy_host=$2
    local path=$3
    local origin=$4
    
    print_header "Testing CORS: ${path}"
    
    echo ""
    echo -e "${YELLOW}NGINX Ingress CORS:${NC}"
    nginx_cors=$(curl -k -s -X OPTIONS -I \
        -H "Origin: ${origin}" \
        -H "Access-Control-Request-Method: POST" \
        -H "Access-Control-Request-Headers: Authorization, Content-Type" \
        "https://${nginx_host}${path}" 2>/dev/null | grep -i "access-control" || echo "No CORS headers")
    echo "${nginx_cors}"
    
    echo ""
    echo -e "${YELLOW}Envoy Gateway CORS:${NC}"
    envoy_cors=$(curl -k -s -X OPTIONS -I \
        -H "Origin: ${origin}" \
        -H "Access-Control-Request-Method: POST" \
        -H "Access-Control-Request-Headers: Authorization, Content-Type" \
        "https://${envoy_host}${path}" 2>/dev/null | grep -i "access-control" || echo "No CORS headers")
    echo "${envoy_cors}"
    
    echo ""
    if [ "${nginx_cors}" = "${envoy_cors}" ]; then
        print_status "CORS headers match"
    else
        print_warning "CORS headers differ (may be expected due to implementation differences)"
    fi
}

# Test redirects
test_redirect() {
    local nginx_host=$1
    local envoy_host=$2
    local path=$3
    
    print_header "Testing Redirect: ${path}"
    
    echo ""
    echo -e "${YELLOW}NGINX Ingress:${NC}"
    nginx_redirect=$(curl -k -s -I "https://${nginx_host}${path}" | grep -i "location:" || echo "No redirect")
    echo "${nginx_redirect}"
    
    echo ""
    echo -e "${YELLOW}Envoy Gateway:${NC}"
    envoy_redirect=$(curl -k -s -I "https://${envoy_host}${path}" | grep -i "location:" || echo "No redirect")
    echo "${envoy_redirect}"
    
    echo ""
    if [ "${nginx_redirect}" = "${envoy_redirect}" ]; then
        print_status "Redirect behavior matches"
    else
        print_warning "Redirect behavior differs"
    fi
}

# Test large headers
test_large_headers() {
    local nginx_host=$1
    local envoy_host=$2
    local path=$3
    
    print_header "Testing Large Headers Support"
    
    # Generate 64KB header
    LARGE_HEADER=$(head -c 65536 /dev/urandom | base64 | tr -d '\n')
    
    echo ""
    echo -e "${YELLOW}NGINX Ingress with 64KB header:${NC}"
    nginx_result=$(curl -k -s -o /dev/null -w "%{http_code}" \
        -H "X-Large-Header: ${LARGE_HEADER}" \
        "https://${nginx_host}${path}" 2>/dev/null || echo "000")
    echo "  Status: ${nginx_result}"
    
    if [ "${nginx_result}" = "200" ] || [ "${nginx_result}" = "404" ]; then
        print_status "Large headers handled successfully"
    elif [ "${nginx_result}" = "431" ]; then
        print_error "Request header too large (431)"
    else
        print_warning "Unexpected response: ${nginx_result}"
    fi
    
    echo ""
    echo -e "${YELLOW}Envoy Gateway with 64KB header:${NC}"
    envoy_result=$(curl -k -s -o /dev/null -w "%{http_code}" \
        -H "X-Large-Header: ${LARGE_HEADER}" \
        "https://${envoy_host}${path}" 2>/dev/null || echo "000")
    echo "  Status: ${envoy_result}"
    
    if [ "${envoy_result}" = "200" ] || [ "${envoy_result}" = "404" ]; then
        print_status "Large headers handled successfully"
    elif [ "${envoy_result}" = "431" ]; then
        print_error "Request header too large (431)"
    else
        print_warning "Unexpected response: ${envoy_result}"
    fi
    
    echo ""
    if [ "${nginx_result}" = "${envoy_result}" ]; then
        print_status "Large header handling matches"
    else
        print_warning "Large header handling differs: NGINX=${nginx_result}, Envoy=${envoy_result}"
    fi
}

# Performance comparison
performance_test() {
    local nginx_host=$1
    local envoy_host=$2
    local path=$3
    local iterations=${4:-10}
    
    print_header "Performance Test (${iterations} requests)"
    
    echo ""
    echo -e "${YELLOW}Testing NGINX Ingress...${NC}"
    nginx_times=""
    for i in $(seq 1 ${iterations}); do
        time=$(curl -k -s -o /dev/null -w "%{time_total}" "https://${nginx_host}${path}" 2>/dev/null || echo "0")
        nginx_times="${nginx_times} ${time}"
    done
    nginx_avg=$(echo "${nginx_times}" | awk '{sum=0; for(i=1;i<=NF;i++)sum+=$i; print sum/NF}')
    echo "  Average time: ${nginx_avg}s"
    
    echo ""
    echo -e "${YELLOW}Testing Envoy Gateway...${NC}"
    envoy_times=""
    for i in $(seq 1 ${iterations}); do
        time=$(curl -k -s -o /dev/null -w "%{time_total}" "https://${envoy_host}${path}" 2>/dev/null || echo "0")
        envoy_times="${envoy_times} ${time}"
    done
    envoy_avg=$(echo "${envoy_times}" | awk '{sum=0; for(i=1;i<=NF;i++)sum+=$i; print sum/NF}')
    echo "  Average time: ${envoy_avg}s"
    
    echo ""
    diff=$(echo "${nginx_avg} - ${envoy_avg}" | bc -l 2>/dev/null || echo "0")
    pct=$(echo "scale=2; (${diff} / ${nginx_avg}) * 100" | bc -l 2>/dev/null || echo "0")
    
    if (( $(echo "${pct} > 10" | bc -l 2>/dev/null) )); then
        print_info "Envoy is ${pct}% faster"
    elif (( $(echo "${pct} < -10" | bc -l 2>/dev/null) )); then
        pct_abs=$(echo "${pct}" | tr -d '-')
        print_info "NGINX is ${pct_abs}% faster"
    else
        print_status "Performance is similar (within 10%)"
    fi
}

# Main comparison suite
main() {
    print_header "NGINX Ingress vs Envoy Gateway Comparison"
    
    echo ""
    echo "Configuration:"
    echo "  NGINX Dashboard: ${NGINX_HOST}"
    echo "  Envoy Dashboard: ${ENVOY_HOST}"
    echo "  NGINX API: ${NGINX_API_HOST}"
    echo "  Envoy API: ${ENVOY_API_HOST}"
    echo ""
    
    # Test 1: Dashboard main page
    compare_endpoints "/dashboard/" "${NGINX_HOST}" "${ENVOY_HOST}"
    
    # Test 2: Dashboard redirect
    test_redirect "${NGINX_HOST}" "${ENVOY_HOST}" "/dashboard"
    
    # Test 3: API health check
    compare_endpoints "/api/boarding/health" "${NGINX_API_HOST}" "${ENVOY_API_HOST}"
    
    # Test 4: CORS
    test_cors "${NGINX_API_HOST}" "${ENVOY_API_HOST}" "/api/boarding" "https://merchantfraud-fesp-uk.finfis.com"
    
    # Test 5: Large headers
    test_large_headers "${NGINX_API_HOST}" "${ENVOY_API_HOST}" "/api/boarding/health"
    
    # Test 6: Performance
    performance_test "${NGINX_HOST}" "${ENVOY_HOST}" "/dashboard/" 10
    
    # Summary
    print_header "Comparison Complete"
    echo ""
    print_info "Review the results above to validate Envoy Gateway behavior"
    print_info "Check /tmp/response_*.txt and /tmp/headers_*.txt for detailed responses"
}

# Parse command line arguments
case "${1:-full}" in
    endpoint)
        if [ $# -lt 4 ]; then
            echo "Usage: $0 endpoint <path> <nginx-host> <envoy-host>"
            exit 1
        fi
        compare_endpoints "$2" "$3" "$4"
        ;;
    cors)
        if [ $# -lt 5 ]; then
            echo "Usage: $0 cors <nginx-host> <envoy-host> <path> <origin>"
            exit 1
        fi
        test_cors "$2" "$3" "$4" "$5"
        ;;
    redirect)
        if [ $# -lt 4 ]; then
            echo "Usage: $0 redirect <nginx-host> <envoy-host> <path>"
            exit 1
        fi
        test_redirect "$2" "$3" "$4"
        ;;
    headers)
        if [ $# -lt 4 ]; then
            echo "Usage: $0 headers <nginx-host> <envoy-host> <path>"
            exit 1
        fi
        test_large_headers "$2" "$3" "$4"
        ;;
    performance)
        if [ $# -lt 4 ]; then
            echo "Usage: $0 performance <nginx-host> <envoy-host> <path> [iterations]"
            exit 1
        fi
        performance_test "$2" "$3" "$4" "${5:-10}"
        ;;
    full)
        main
        ;;
    help)
        echo "Usage: $0 [command]"
        echo ""
        echo "Commands:"
        echo "  full                                           - Run full comparison suite (default)"
        echo "  endpoint <path> <nginx-host> <envoy-host>     - Compare single endpoint"
        echo "  cors <nginx-host> <envoy-host> <path> <origin> - Test CORS configuration"
        echo "  redirect <nginx-host> <envoy-host> <path>     - Test redirect behavior"
        echo "  headers <nginx-host> <envoy-host> <path>      - Test large header support"
        echo "  performance <nginx-host> <envoy-host> <path> [N] - Performance test (N iterations)"
        echo "  help                                           - Show this help"
        exit 0
        ;;
    *)
        echo "Unknown command: $1"
        echo "Run '$0 help' for usage"
        exit 1
        ;;
esac
