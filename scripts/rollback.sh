#!/bin/bash
set -euo pipefail

# Rollback script for Gateway API migration
# Quickly reverts traffic to NGINX Ingress Controller

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_header() {
    echo ""
    echo -e "${RED}========================================${NC}"
    echo -e "${RED}$1${NC}"
    echo -e "${RED}========================================${NC}"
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

# Confirmation prompt
confirm_rollback() {
    print_header "!!! ROLLBACK WARNING !!!"
    echo ""
    echo "This will:"
    echo "  1. Delete Gateway API HTTPRoute resources"
    echo "  2. Restore traffic to NGINX Ingress Controller"
    echo "  3. Keep Gateway API Controller running (for future retry)"
    echo ""
    print_warning "This operation cannot be easily undone!"
    echo ""
    read -p "Are you sure you want to rollback? (type 'yes' to confirm): " confirmation
    
    if [ "${confirmation}" != "yes" ]; then
        echo "Rollback cancelled"
        exit 0
    fi
}

# Backup current Gateway API resources
backup_resources() {
    print_header "Step 1: Backing up Gateway API resources"
    
    local backup_dir="./backup-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "${backup_dir}"
    
    echo "Backup directory: ${backup_dir}"
    
    # Backup Gateway
    kubectl get gateway -A -o yaml > "${backup_dir}/gateways.yaml" 2>/dev/null || true
    print_status "Backed up Gateway resources"
    
    # Backup HTTPRoutes
    kubectl get httproute -A -o yaml > "${backup_dir}/httproutes.yaml" 2>/dev/null || true
    print_status "Backed up HTTPRoute resources"
    
    # Backup TLSRoutes
    kubectl get tlsroute -A -o yaml > "${backup_dir}/tlsroutes.yaml" 2>/dev/null || true
    print_status "Backed up TLSRoute resources"
    
    # Backup policies
    kubectl get clientsettingspolicy,backendtlspolicy -A -o yaml > "${backup_dir}/policies.yaml" 2>/dev/null || true
    print_status "Backed up Policy resources"
    
    echo ""
    print_status "All resources backed up to: ${backup_dir}"
}

# Delete HTTPRoute resources
delete_httproutes() {
    print_header "Step 2: Deleting HTTPRoute resources"
    
    # List all HTTPRoutes
    local httproutes=$(kubectl get httproute -A -o json | jq -r '.items[] | "\(.metadata.namespace) \(.metadata.name)"')
    
    if [ -z "${httproutes}" ]; then
        print_warning "No HTTPRoute resources found"
        return
    fi
    
    echo "${httproutes}" | while read namespace name; do
        echo "Deleting HTTPRoute: ${namespace}/${name}"
        kubectl delete httproute "${name}" -n "${namespace}" --ignore-not-found
    done
    
    print_status "HTTPRoute resources deleted"
}

# Delete TLSRoute resources
delete_tlsroutes() {
    print_header "Step 3: Deleting TLSRoute resources"
    
    local tlsroutes=$(kubectl get tlsroute -A -o json 2>/dev/null | jq -r '.items[] | "\(.metadata.namespace) \(.metadata.name)"' || echo "")
    
    if [ -z "${tlsroutes}" ]; then
        print_warning "No TLSRoute resources found"
        return
    fi
    
    echo "${tlsroutes}" | while read namespace name; do
        echo "Deleting TLSRoute: ${namespace}/${name}"
        kubectl delete tlsroute "${name}" -n "${namespace}" --ignore-not-found
    done
    
    print_status "TLSRoute resources deleted"
}

# Verify NGINX Ingress is healthy
verify_nginx_ingress() {
    print_header "Step 4: Verifying NGINX Ingress Controller"
    
    # Check deployment
    local nginx_pods=$(kubectl get pods -n ingress-nginx -l app.kubernetes.io/component=controller --no-headers | grep -c "Running" || echo 0)
    
    if [ ${nginx_pods} -gt 0 ]; then
        print_status "NGINX Ingress Controller is running (${nginx_pods} pods)"
    else
        print_error "NGINX Ingress Controller is not running!"
        echo ""
        echo "Please start NGINX Ingress Controller manually:"
        echo "  kubectl rollout restart deployment/ingress-nginx-controller -n ingress-nginx"
        exit 1
    fi
    
    # Check service
    local lb_hostname=$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "")
    
    if [ -n "${lb_hostname}" ]; then
        print_status "LoadBalancer endpoint: ${lb_hostname}"
    else
        print_warning "LoadBalancer endpoint not ready yet"
    fi
    
    # List existing Ingress resources
    echo ""
    echo "Existing Ingress resources:"
    kubectl get ingress -A --no-headers | while read ns name class hosts address ports age; do
        echo "  ${ns}/${name} -> ${hosts}"
    done
}

# Update DNS (if applicable)
update_dns() {
    print_header "Step 5: DNS Update Required"
    
    local nginx_lb=$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "")
    
    if [ -n "${nginx_lb}" ]; then
        print_warning "Update your DNS records to point to NGINX Ingress:"
        echo "  LoadBalancer: ${nginx_lb}"
        echo ""
        echo "If using weighted DNS for traffic split, update weights to:"
        echo "  NGINX Ingress: 100%"
        echo "  Gateway API: 0%"
    else
        print_error "Could not determine NGINX Ingress endpoint"
    fi
}

# Update ArgoCD applications
update_argocd() {
    print_header "Step 6: Updating ArgoCD Applications"
    
    # Check if ArgoCD is being used
    if ! kubectl get application -n argocd gateway-api-resources 2>/dev/null; then
        print_warning "ArgoCD application not found, skipping"
        return
    fi
    
    print_warning "Manual action required:"
    echo "  1. Update ArgoCD application 'gateway-api-resources'"
    echo "     Set: migration.parallelMode=false"
    echo "  2. Or delete the ArgoCD application:"
    echo "     kubectl delete application -n argocd gateway-api-resources"
}

# Provide next steps
next_steps() {
    print_header "Rollback Complete"
    
    echo ""
    print_status "Gateway API resources have been removed"
    print_status "Traffic is now flowing through NGINX Ingress Controller"
    echo ""
    echo "Next steps:"
    echo "  1. Verify applications are working:"
    echo "     ./scripts/validate-migration.sh health"
    echo ""
    echo "  2. Monitor NGINX Ingress logs:"
    echo "     kubectl logs -n ingress-nginx -l app.kubernetes.io/component=controller -f"
    echo ""
    echo "  3. Check application endpoints"
    echo ""
    echo "  4. If needed, you can retry Gateway API migration later"
    echo "     The controller is still running and ready"
    echo ""
    echo "  5. To fully remove Gateway API:"
    echo "     kubectl delete deployment nginx-gateway-fabric -n nginx-gateway"
    echo "     kubectl delete gateway nginx-gateway -n nginx-gateway"
    echo "     kubectl delete gatewayclass nginx"
    echo ""
    echo "Backup location: Check the backup directory created in Step 1"
}

# Rollback specific namespaces only
rollback_namespace() {
    local namespace=$1
    
    print_header "Rolling back namespace: ${namespace}"
    
    # Delete HTTPRoutes in namespace
    kubectl delete httproute --all -n "${namespace}"
    kubectl delete tlsroute --all -n "${namespace}" 2>/dev/null || true
    
    print_status "Rolled back ${namespace}"
}

# Main function
main() {
    case "${1:-full}" in
        full)
            confirm_rollback
            backup_resources
            delete_httproutes
            delete_tlsroutes
            verify_nginx_ingress
            update_dns
            update_argocd
            next_steps
            ;;
        namespace)
            if [ $# -lt 2 ]; then
                print_error "Usage: $0 namespace <namespace-name>"
                exit 1
            fi
            rollback_namespace "$2"
            ;;
        backup-only)
            backup_resources
            ;;
        verify)
            verify_nginx_ingress
            ;;
        help)
            echo "Usage: $0 [command]"
            echo ""
            echo "Commands:"
            echo "  full              - Full rollback (default)"
            echo "  namespace <name>  - Rollback specific namespace only"
            echo "  backup-only       - Just backup resources without rollback"
            echo "  verify            - Verify NGINX Ingress status"
            echo "  help              - Show this help"
            exit 0
            ;;
        *)
            print_error "Unknown command: $1"
            echo "Run '$0 help' for usage"
            exit 1
            ;;
    esac
}

main "$@"
