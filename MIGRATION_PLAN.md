# Gateway API Migration Plan

## Executive Summary

**Current State:**
- NGINX Ingress Controller managed by ArgoCD
- AWS EKS IPv6 cluster
- Network Load Balancer with TargetGroupBinding (IP mode)
- OpenTelemetry → Grafana Cloud
- Large header size requirements (128k buffers for user entitlements)
- Complex CORS configurations

**Target State:**
- Kubernetes Gateway API (Standard)
- NGINX Gateway Fabric (Recommended) OR Envoy Gateway (Alternative)
- Maintain all current functionality
- Zero-downtime migration

## Gateway API Implementation Choice

### Primary Recommendation: NGINX Gateway Fabric

**Pros:**
- ✅ Direct migration path from NGINX Ingress Controller
- ✅ Familiar NGINX configuration patterns
- ✅ Proven header size handling capabilities
- ✅ Native OpenTelemetry support
- ✅ GA stability (v1.5+)
- ✅ Lower operational complexity
- ✅ Full IPv6 dual-stack support

**Cons:**
- ⚠️ Limited advanced traffic splitting (use for basic canary)
- ⚠️ Fewer service mesh features vs Istio

**Best For:** Your use case - migration from NGINX Ingress with minimal disruption

### Alternative: Envoy Gateway

**Pros:**
- ✅ CNCF project with strong community
- ✅ Advanced traffic management (weighted routing, mirroring)
- ✅ Extensive filter ecosystem
- ✅ Better observability features
- ✅ Future-proof architecture

**Cons:**
- ⚠️ Steeper learning curve from NGINX
- ⚠️ More complex troubleshooting
- ⚠️ Different performance characteristics

**Best For:** If you need advanced traffic management or planning service mesh

### Not Recommended for Your Case

**AWS Gateway API Controller:**
- ❌ VPC Lattice may not support large headers well
- ❌ Beta status, less mature
- ❌ AWS lock-in
- ❌ Limited CORS handling

**Istio:**
- ❌ Overkill for your needs
- ❌ High operational complexity
- ❌ Steeper learning curve
- ❌ Resource overhead from sidecars

## Migration Strategy: Blue-Green with Parallel Running

### Phase 1: Preparation (Week 1-2)
- Install Gateway API CRDs
- Deploy NGINX Gateway Fabric alongside existing NGINX Ingress
- Create parallel Gateway/HTTPRoute resources
- Validate functionality

### Phase 2: Testing (Week 2-3)
- Internal testing via Gateway API routes
- Header size validation
- CORS testing
- SSL/TLS verification
- Performance benchmarking

### Phase 3: Traffic Split (Week 3-4)
- DNS weighted routing: 10% → 25% → 50% → 75% → 100%
- Monitor metrics, latency, errors
- Rollback plan ready

### Phase 4: Cutover (Week 4-5)
- Full traffic to Gateway API
- Deprecate old Ingress resources
- Cleanup NGINX Ingress Controller

### Phase 5: Optimization (Week 5-6)
- Fine-tune configurations
- Optimize resource allocation
- Enhanced monitoring

## Architecture Diagrams

### Current Architecture
```
Internet → NLB (IPv6) → NGINX Ingress Controller Pods → Services → App Pods
                                ↓
                         OTEL Traces/Metrics → Grafana Cloud
```

### Target Architecture (NGINX Gateway Fabric)
```
Internet → NLB (IPv6) → NGINX Gateway Pods → Services → App Pods
                                ↓
                    Gateway API Resources (HTTPRoute, TLSRoute)
                                ↓
                         OTEL Traces/Metrics → Grafana Cloud
```

## NGINX Ingress vs Gateway API Mapping

| NGINX Ingress | Gateway API Equivalent | Notes |
|---------------|------------------------|-------|
| `Ingress` resource | `HTTPRoute` + `Gateway` | More expressive, role-based |
| `nginx.ingress.kubernetes.io/backend-protocol: HTTPS` | `HTTPRoute.spec.rules[].backendRefs[].port: 443` + BackendTLSPolicy | Explicit TLS to backend |
| `nginx.ingress.kubernetes.io/rewrite-target` | `HTTPRoute.spec.rules[].filters[].type: URLRewrite` | Native rewrite support |
| `nginx.ingress.kubernetes.io/ssl-passthrough` | `TLSRoute` | L4 TLS routing |
| `nginx.ingress.kubernetes.io/enable-cors` | `HTTPRoute.spec.rules[].filters[].type: ResponseHeaderModifier` | Policy-based |
| `nginx.ingress.kubernetes.io/configuration-snippet` | `BackendPolicy` or `ExtensionRef` | Implementation-specific |
| ConfigMap global settings | `GatewayClass.spec.parametersRef` | Cluster-wide config |

## Key Configuration Mappings

### 1. Header Size Configuration

**NGINX Ingress (Current):**
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: ingress-nginx-controller
data:
  client-header-buffer-size: "2k"
  large-client-header-buffers: "4 128k"
```

**NGINX Gateway Fabric (Target):**
```yaml
apiVersion: gateway.nginx.org/v1alpha1
kind: NginxGateway
metadata:
  name: nginx-gateway-config
spec:
  logging:
    level: info
  
  # Equivalent configuration via NginxProxy resource
  ---
apiVersion: gateway.nginx.org/v1alpha1
kind: NginxProxy
metadata:
  name: nginx-proxy-config
spec:
  # These settings require using snippets or custom patches
  # NGINX Gateway Fabric uses sensible defaults
  # For custom buffer sizes, use implementation-specific extensions
  telemetry:
    exporter:
      endpoint: grafana-cloud-grafana-agent.monitoring.svc.cluster.local:4317
```

**Note:** NGINX Gateway Fabric has higher default buffer sizes than standard NGINX. For explicit control, you may need to use implementation-specific policies.

### 2. OpenTelemetry Configuration

**NGINX Ingress (Current):**
```yaml
enable-opentelemetry: "true"
otlp-collector-host: grafana-cloud-grafana-agent.monitoring.svc.cluster.local
opentelemetry-operation-name: HTTP $request_method $service_name
opentelemetry-trust-incoming-span: "true"
```

**Gateway API (Target):**
```yaml
apiVersion: gateway.nginx.org/v1alpha1
kind: NginxGateway
metadata:
  name: nginx-gateway
spec:
  telemetry:
    exporter:
      endpoint: grafana-cloud-grafana-agent.monitoring.svc.cluster.local:4317
      interval: 30s
      batchSize: 512
    spanAttributes:
      - key: service.name
        value: ${SERVICE_NAME}
      - key: http.method
        value: ${REQUEST_METHOD}
```

### 3. CORS Configuration

**NGINX Ingress (Current):**
```yaml
annotations:
  nginx.ingress.kubernetes.io/enable-cors: "true"
  nginx.ingress.kubernetes.io/cors-allow-origin: "https://merchantfraud-fesp-uk.finfis.com"
  nginx.ingress.kubernetes.io/cors-allow-methods: "GET, POST, PUT, DELETE, OPTIONS"
  nginx.ingress.kubernetes.io/cors-allow-headers: "Authorization, Content-Type"
```

**Gateway API (Target):**
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: merchantfraud-route
spec:
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /api
      method: OPTIONS
    filters:
    - type: ResponseHeaderModifier
      responseHeaderModifier:
        add:
        - name: Access-Control-Allow-Origin
          value: "https://merchantfraud-fesp-uk.finfis.com"
        - name: Access-Control-Allow-Methods
          value: "GET, POST, PUT, DELETE, OPTIONS"
        - name: Access-Control-Allow-Headers
          value: "Authorization, Content-Type"
        - name: Access-Control-Max-Age
          value: "3600"
    backendRefs:
    - name: cors-dummy  # Returns 204 for OPTIONS
      port: 80
  - matches:
    - path:
        type: PathPrefix
        value: /api
    filters:
    - type: ResponseHeaderModifier
      responseHeaderModifier:
        add:
        - name: Access-Control-Allow-Origin
          value: "https://merchantfraud-fesp-uk.finfis.com"
    backendRefs:
    - name: merchantfraud-boarding-service
      port: 8080
```

## File Structure Created

```
gateWayAPI/
├── MIGRATION_PLAN.md (this file)
├── helm/
│   ├── nginx-gateway-fabric/
│   │   ├── Chart.yaml
│   │   ├── values.yaml
│   │   ├── values-dev.yaml
│   │   ├── values-prod.yaml
│   │   └── templates/
│   │       ├── gateway-class.yaml
│   │       ├── gateway.yaml
│   │       ├── httproutes/
│   │       ├── tlsroutes/
│   │       ├── policies/
│   │       └── monitoring/
│   └── envoy-gateway/ (alternative)
├── manifests/
│   ├── gateway-api-crds/
│   ├── nginx-gateway-fabric/
│   └── migration/
│       ├── parallel-deployment/
│       └── rollback/
├── argocd/
│   ├── gateway-api-controller.yaml
│   ├── gateway-resources.yaml
│   └── applications/
├── scripts/
│   ├── install-gateway-api.sh
│   ├── migrate-ingress-to-httproute.sh
│   ├── validate-migration.sh
│   └── rollback.sh
└── docs/
    ├── annotation-mapping.md
    ├── troubleshooting.md
    └── runbooks/
```

## Best Practices Applied

1. **Keep TargetGroupBinding (IP Mode)** ✅
   - Optimal for IPv6 EKS
   - Direct pod-to-NLB communication
   - Better health checks

2. **Dual Gateway Deployment During Migration** ✅
   - Run both NGINX Ingress and Gateway API in parallel
   - Gradual traffic shift
   - Easy rollback

3. **GitOps with ArgoCD** ✅
   - All resources in Git
   - Automated sync
   - Audit trail

4. **Observability First** ✅
   - OTEL integration from day 1
   - Comprehensive metrics
   - Distributed tracing

5. **Policy-Based Configuration** ✅
   - Separation of concerns
   - Reusable policies
   - Clear ownership

## Success Criteria

- ✅ Zero downtime during migration
- ✅ All existing routes working via Gateway API
- ✅ Header size issues resolved
- ✅ CORS functioning correctly
- ✅ OTEL traces flowing to Grafana Cloud
- ✅ SSL/TLS termination working
- ✅ Performance equal or better than NGINX Ingress
- ✅ ArgoCD managing all resources
- ✅ Rollback tested and documented

## Timeline

**Total Duration: 5-6 weeks**

- Week 1-2: Setup and parallel deployment
- Week 2-3: Testing and validation
- Week 3-4: Gradual traffic migration
- Week 4-5: Complete cutover
- Week 5-6: Optimization and cleanup

## Next Steps

1. Review this plan and choose implementation (NGINX Gateway Fabric recommended)
2. Review generated Helm charts and manifests
3. Set up development environment
4. Execute Phase 1 installation
5. Begin testing

## Support and Resources

- **NGINX Gateway Fabric Docs:** https://docs.nginx.com/nginx-gateway-fabric/
- **Gateway API Docs:** https://gateway-api.sigs.k8s.io/
- **IPv6 EKS Best Practices:** https://aws.github.io/aws-eks-best-practices/networking/ipv6/
