#!/bin/bash
set -euo pipefail

# Script to migrate NGINX Ingress resources to Gateway API HTTPRoutes
# This script helps with the migration process by analyzing existing Ingress resources

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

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

print_header "NGINX Ingress to Gateway API Migration Tool"

# Check if kubectl is available
if ! command -v kubectl &> /dev/null; then
    print_error "kubectl not found"
    exit 1
fi

# Function to analyze an Ingress resource
analyze_ingress() {
    local namespace=$1
    local name=$2
    
    echo ""
    echo -e "${YELLOW}Analyzing Ingress: ${namespace}/${name}${NC}"
    
    # Get Ingress details
    local ingress_json=$(kubectl get ingress "${name}" -n "${namespace}" -o json)
    
    # Extract annotations
    local annotations=$(echo "${ingress_json}" | jq -r '.metadata.annotations // {} | to_entries[] | "\(.key)=\(.value)"')
    
    # Check for NGINX-specific annotations
    echo ""
    echo "NGINX Annotations found:"
    echo "${annotations}" | grep "nginx.ingress.kubernetes.io" || echo "  None"
    
    # Map common annotations to Gateway API
    echo ""
    echo "Gateway API Equivalent:"
    
    # Backend protocol
    if echo "${annotations}" | grep -q "backend-protocol"; then
        local protocol=$(echo "${annotations}" | grep "backend-protocol" | cut -d= -f2)
        echo "  - Backend Protocol: ${protocol}"
        echo "    → Use BackendTLSPolicy if HTTPS"
    fi
    
    # Rewrite target
    if echo "${annotations}" | grep -q "rewrite-target"; then
        local rewrite=$(echo "${annotations}" | grep "rewrite-target" | cut -d= -f2)
        echo "  - Rewrite Target: ${rewrite}"
        echo "    → Use HTTPRoute.spec.rules[].filters[].type: URLRewrite"
    fi
    
    # CORS
    if echo "${annotations}" | grep -q "enable-cors"; then
        echo "  - CORS enabled"
        echo "    → Use HTTPRoute.spec.rules[].filters[].type: ResponseHeaderModifier"
        
        if echo "${annotations}" | grep -q "cors-allow-origin"; then
            local origin=$(echo "${annotations}" | grep "cors-allow-origin" | cut -d= -f2)
            echo "    → Allow-Origin: ${origin}"
        fi
    fi
    
    # SSL Passthrough
    if echo "${annotations}" | grep -q "ssl-passthrough.*true"; then
        print_warning "  SSL Passthrough detected"
        echo "    → Use TLSRoute instead of HTTPRoute"
    fi
    
    # Configuration snippets
    if echo "${annotations}" | grep -q "configuration-snippet"; then
        print_warning "  Configuration snippet detected"
        echo "    → May require custom NGINX configuration or policy"
    fi
    
    # Extract rules
    echo ""
    echo "Rules:"
    local rules=$(echo "${ingress_json}" | jq -r '.spec.rules[] | "  Host: \(.host // "any") | Paths: \(.http.paths | length)"')
    echo "${rules}"
    
    # Extract backends
    echo ""
    echo "Backends:"
    local backends=$(echo "${ingress_json}" | jq -r '.spec.rules[].http.paths[] | "  Service: \(.backend.service.name):\(.backend.service.port.number // .backend.service.port.name)"')
    echo "${backends}" | sort -u
}

# Function to list all NGINX Ingress resources
list_ingresses() {
    print_header "Scanning for NGINX Ingress Resources"
    
    # Get all ingresses with nginx ingressClassName or nginx annotations
    local ingresses=$(kubectl get ingress -A -o json | jq -r '.items[] | select(.metadata.annotations["kubernetes.io/ingress.class"] == "nginx" or .spec.ingressClassName == "nginx") | "\(.metadata.namespace) \(.metadata.name)"')
    
    if [ -z "$ingresses" ]; then
        print_warning "No NGINX Ingress resources found"
        return
    fi
    
    echo "${ingresses}" | while read namespace name; do
        analyze_ingress "${namespace}" "${name}"
    done
}

# Function to create HTTPRoute template
create_httproute_template() {
    local namespace=$1
    local name=$2
    local output_file="${name}-httproute.yaml"
    
    echo ""
    echo -e "${YELLOW}Creating HTTPRoute template: ${output_file}${NC}"
    
    cat > "${output_file}" <<EOF
# Generated HTTPRoute for ${namespace}/${name}
# Please review and customize as needed
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: ${name}-gwapi
  namespace: ${namespace}
  labels:
    migrated-from: ingress
    original-name: ${name}
spec:
  parentRefs:
  - name: nginx-gateway
    namespace: nginx-gateway
    sectionName: https
  
  hostnames:
  - "example.com"  # UPDATE THIS
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: my-service  # UPDATE THIS
      port: 80  # UPDATE THIS
      weight: 100
    
    # Optional: Add filters
    filters:
    # For URL rewriting
    # - type: URLRewrite
    #   urlRewrite:
    #     path:
    #       type: ReplacePrefixMatch
    #       replacePrefixMatch: /
    
    # For CORS
    # - type: ResponseHeaderModifier
    #   responseHeaderModifier:
    #     add:
    #     - name: Access-Control-Allow-Origin
    #       value: "https://example.com"
EOF
    
    print_status "Template created: ${output_file}"
}

# Function to perform dry-run migration
dry_run_migration() {
    print_header "Migration Dry Run"
    
    echo "This will show what would be migrated without making changes"
    echo ""
    
    # Check if Gateway API CRDs are installed
    if ! kubectl get crd gateways.gateway.networking.k8s.io &>/dev/null; then
        print_error "Gateway API CRDs not installed"
        echo "Install with: kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.0/standard-install.yaml"
        return 1
    fi
    print_status "Gateway API CRDs installed"
    
    # Check if NGINX Gateway Fabric is running
    if ! kubectl get deployment -n nginx-gateway nginx-gateway-fabric &>/dev/null; then
        print_warning "NGINX Gateway Fabric not found in nginx-gateway namespace"
    else
        print_status "NGINX Gateway Fabric is running"
    fi
    
    # Check if Gateway resource exists
    if ! kubectl get gateway nginx-gateway -n nginx-gateway &>/dev/null; then
        print_warning "Gateway 'nginx-gateway' not found"
        echo "Create with: kubectl apply -f helm/nginx-gateway-fabric/templates/gateway.yaml"
    else
        print_status "Gateway 'nginx-gateway' exists"
    fi
}

# Function to validate HTTPRoute
validate_httproute() {
    local file=$1
    
    echo ""
    echo -e "${YELLOW}Validating HTTPRoute: ${file}${NC}"
    
    # Check if file exists
    if [ ! -f "${file}" ]; then
        print_error "File not found: ${file}"
        return 1
    fi
    
    # Dry-run apply
    if kubectl apply --dry-run=client -f "${file}" &>/dev/null; then
        print_status "HTTPRoute syntax is valid"
    else
        print_error "HTTPRoute syntax is invalid"
        kubectl apply --dry-run=client -f "${file}"
        return 1
    fi
    
    # Server-side dry-run (requires API server validation)
    if kubectl apply --dry-run=server -f "${file}" &>/dev/null; then
        print_status "HTTPRoute passed server-side validation"
    else
        print_warning "HTTPRoute has server-side validation issues"
        kubectl apply --dry-run=server -f "${file}"
    fi
}

# Main menu
show_menu() {
    echo ""
    echo "Migration Options:"
    echo "  1) List all NGINX Ingress resources"
    echo "  2) Analyze specific Ingress"
    echo "  3) Create HTTPRoute template"
    echo "  4) Validate HTTPRoute file"
    echo "  5) Dry-run migration check"
    echo "  6) Exit"
    echo ""
}

# Main script
main() {
    if [ $# -eq 0 ]; then
        # Interactive mode
        while true; do
            show_menu
            read -p "Select option: " choice
            
            case $choice in
                1)
                    list_ingresses
                    ;;
                2)
                    read -p "Enter namespace: " ns
                    read -p "Enter ingress name: " ing_name
                    analyze_ingress "${ns}" "${ing_name}"
                    ;;
                3)
                    read -p "Enter namespace: " ns
                    read -p "Enter name: " ing_name
                    create_httproute_template "${ns}" "${ing_name}"
                    ;;
                4)
                    read -p "Enter HTTPRoute file path: " file
                    validate_httproute "${file}"
                    ;;
                5)
                    dry_run_migration
                    ;;
                6)
                    echo "Exiting..."
                    exit 0
                    ;;
                *)
                    print_error "Invalid option"
                    ;;
            esac
        done
    else
        # Command-line mode
        case "$1" in
            list)
                list_ingresses
                ;;
            analyze)
                if [ $# -lt 3 ]; then
                    print_error "Usage: $0 analyze <namespace> <name>"
                    exit 1
                fi
                analyze_ingress "$2" "$3"
                ;;
            template)
                if [ $# -lt 3 ]; then
                    print_error "Usage: $0 template <namespace> <name>"
                    exit 1
                fi
                create_httproute_template "$2" "$3"
                ;;
            validate)
                if [ $# -lt 2 ]; then
                    print_error "Usage: $0 validate <file>"
                    exit 1
                fi
                validate_httproute "$2"
                ;;
            dry-run)
                dry_run_migration
                ;;
            *)
                echo "Usage: $0 {list|analyze|template|validate|dry-run}"
                echo "  Or run without arguments for interactive mode"
                exit 1
                ;;
        esac
    fi
}

main "$@"
