# NGINX Gateway Fabric vs Envoy Gateway - Complete Comparison

Comprehensive comparison to help you choose the right Gateway API implementation for your AWS EKS IPv6 cluster.

## Executive Summary

| Aspect | NGINX Gateway Fabric | Envoy Gateway | Recommendation |
|--------|---------------------|---------------|----------------|
| **Migration Effort** | ⭐⭐⭐⭐⭐ Easiest | ⭐⭐⭐ Moderate | NGINX for faster migration |
| **Team Learning Curve** | ⭐⭐⭐⭐⭐ Minimal | ⭐⭐⭐ Steeper | NGINX if team knows NGINX |
| **Feature Set** | ⭐⭐⭐⭐ Good | ⭐⭐⭐⭐⭐ Excellent | Envoy for advanced needs |
| **Performance** | ⭐⭐⭐⭐⭐ Excellent | ⭐⭐⭐⭐ Very Good | Similar in practice |
| **Maturity** | ⭐⭐⭐⭐ Stable | ⭐⭐⭐⭐ Stable | Both production-ready |
| **Observability** | ⭐⭐⭐⭐ Good | ⭐⭐⭐⭐⭐ Excellent | Envoy has richer metrics |
| **Future-Proofing** | ⭐⭐⭐⭐ Good | ⭐⭐⭐⭐⭐ Better | Envoy for service mesh path |

---

## Quick Decision Tree

```
Do you need advanced traffic management (weighted routing, mirroring, complex A/B)?
├─ NO → Are you currently using NGINX Ingress?
│        ├─ YES → ✅ Choose NGINX Gateway Fabric
│        └─ NO  → Are you planning service mesh in 6-12 months?
│                 ├─ YES → ✅ Choose Envoy Gateway
│                 └─ NO  → ✅ Choose NGINX Gateway Fabric
│
└─ YES → Are you planning service mesh adoption?
          ├─ YES → ✅ Choose Envoy Gateway
          └─ NO  → Do you have time for 2-3 week learning curve?
                   ├─ YES → ✅ Choose Envoy Gateway
                   └─ NO  → ✅ Choose NGINX Gateway Fabric
```

---

## Your Specific Requirements

### Requirement 1: Large Headers (128KB)

**NGINX Gateway Fabric:**
```yaml
# Simple, familiar configuration
apiVersion: gateway.nginx.org/v1alpha1
kind: ClientSettingsPolicy
spec:
  # Can use NGINX directives you already know
  # client_header_buffer_size: 4k
  # large_client_header_buffers: 8 128k
```

**Configuration Effort:** ⭐⭐⭐⭐⭐ (1 hour)
**Result:** ✅ Works perfectly, familiar config

**Envoy Gateway:**
```yaml
# Different terminology and structure
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyProxy
spec:
  bootstrap:
    value: |
      static_resources:
        listeners:
        - per_connection_buffer_limit_bytes: 131072
          http_connection_manager:
            max_request_headers_kb: 128
```

**Configuration Effort:** ⭐⭐⭐ (1 day - learning + testing)
**Result:** ✅ Works well, different approach

**Winner:** NGINX Gateway Fabric (familiarity)

---

### Requirement 2: CORS Configuration

**NGINX Gateway Fabric:**
```yaml
# Standard HTTPRoute with ResponseHeaderModifier
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
spec:
  rules:
  - filters:
    - type: ResponseHeaderModifier
      responseHeaderModifier:
        add:
        - name: Access-Control-Allow-Origin
          value: "https://merchantfraud-fesp-uk.finfis.com"
```

**Envoy Gateway:**
```yaml
# Can use ResponseHeaderModifier (same as NGINX)
# OR use SecurityPolicy (Envoy-specific, more powerful)
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
spec:
  cors:
    allowOrigins:
    - type: Exact
      value: "https://merchantfraud-fesp-uk.finfis.com"
    allowMethods: [GET, POST, PUT, DELETE, OPTIONS]
```

**Winner:** TIE - Both work well, Envoy has more options

---

### Requirement 3: OpenTelemetry to Grafana Cloud

**NGINX Gateway Fabric:**
```yaml
apiVersion: gateway.nginx.org/v1alpha1
kind: NginxGateway
spec:
  observability:
    tracing:
      strategy: otlp
      ratio: 100
```

**Configuration:** Simple, matches current NGINX Ingress config
**Span Structure:** Similar to current NGINX spans
**Dashboard Updates:** Minimal changes needed

**Envoy Gateway:**
```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyProxy
spec:
  telemetry:
    tracing:
      provider:
        type: OpenTelemetry
        host: grafana-cloud-grafana-agent.monitoring.svc.cluster.local
        port: 4317
      samplingRate: 100
```

**Configuration:** Straightforward
**Span Structure:** Richer spans, more internal details
**Dashboard Updates:** Need to update queries, metric names differ

**Winner:** NGINX Gateway Fabric (less dashboard work)

---

### Requirement 4: NodePort + TargetGroupBinding

**NGINX Gateway Fabric:**
```yaml
service:
  type: NodePort
  ports:
    http:
      nodePort: 31080
    https:
      nodePort: 31443
  ipFamilyPolicy: PreferDualStack
```

**TargetGroupBinding:** ✅ Same as current NGINX Ingress
**IPv6 Support:** ✅ Full support
**Works with IP mode:** ✅ Yes

**Envoy Gateway:**
```yaml
service:
  type: NodePort
  ports:
    http:
      nodePort: 32080
    https:
      nodePort: 32443
  ipFamilyPolicy: PreferDualStack
```

**TargetGroupBinding:** ✅ Same as NGINX
**IPv6 Support:** ✅ Full support
**Works with IP mode:** ✅ Yes

**Winner:** TIE - Both work identically

---

### Requirement 5: SSL Passthrough (Dashboard)

**NGINX Gateway Fabric:**
```yaml
# Use TLSRoute
apiVersion: gateway.networking.k8s.io/v1alpha2
kind: TLSRoute
spec:
  hostnames:
  - "dashboard.finfis.com"
  rules:
  - backendRefs:
    - name: dashboard-service
      port: 443
```

**Behavior:** True SSL passthrough, NGINX style

**Envoy Gateway:**
```yaml
# Use TLSRoute (same API)
apiVersion: gateway.networking.k8s.io/v1alpha2
kind: TLSRoute
spec:
  hostnames:
  - "dashboard.finfis.com"
  rules:
  - backendRefs:
    - name: dashboard-service
      port: 443
```

**Behavior:** SSL passthrough, Envoy style (slightly different SNI handling)

**Winner:** NGINX Gateway Fabric (more predictable for NGINX users)

---

## Feature Comparison Matrix

### Core Features

| Feature | NGINX Gateway Fabric | Envoy Gateway | Notes |
|---------|---------------------|---------------|-------|
| **HTTP/HTTPS routing** | ✅ Excellent | ✅ Excellent | Both fully compliant |
| **Path matching** | ✅ Full support | ✅ Full support | Identical |
| **Header matching** | ✅ Full support | ✅ Full support | Identical |
| **Query param matching** | ✅ Full support | ✅ Full support | Identical |
| **URL rewriting** | ✅ Full support | ✅ Full support | Identical |
| **Request/Response headers** | ✅ Full support | ✅ Full support | Identical |
| **Redirects** | ✅ Full support | ✅ Full support | Identical |
| **TLS termination** | ✅ Full support | ✅ Full support | Both excellent |
| **TLS passthrough** | ✅ TLSRoute | ✅ TLSRoute | NGINX more familiar |
| **Backend TLS** | ✅ BackendTLSPolicy | ✅ BackendTLSPolicy | Both support |

### Traffic Management

| Feature | NGINX Gateway Fabric | Envoy Gateway | Notes |
|---------|---------------------|---------------|-------|
| **Traffic splitting (weights)** | ✅ HTTPRoute weights | ✅ HTTPRoute weights | Identical |
| **Session affinity** | ⚠️ Limited | ✅ Full support | Envoy better |
| **Traffic mirroring** | ❌ Not yet | ✅ Supported | Envoy advantage |
| **Circuit breaking** | ⚠️ Basic | ✅ Advanced | Envoy advantage |
| **Retry policies** | ⚠️ Basic | ✅ Advanced | Envoy advantage |
| **Timeout configuration** | ✅ Good | ✅ Excellent | Envoy more granular |
| **Rate limiting** | ✅ NginxProxy | ✅ BackendTrafficPolicy | Both good, different APIs |

### Security

| Feature | NGINX Gateway Fabric | Envoy Gateway | Notes |
|---------|---------------------|---------------|-------|
| **mTLS** | ⚠️ Limited | ✅ Full support | Envoy better for service mesh |
| **JWT validation** | ⚠️ External | ✅ Built-in | Envoy advantage |
| **CORS** | ✅ ResponseHeaderModifier | ✅ SecurityPolicy | Both work, Envoy more powerful |
| **WAF integration** | ✅ Via annotations | ✅ Via external auth | Similar |
| **IP allowlisting** | ✅ ClientSettingsPolicy | ✅ SecurityPolicy | Both support |

### Observability

| Feature | NGINX Gateway Fabric | Envoy Gateway | Notes |
|---------|---------------------|---------------|-------|
| **Access logs** | ✅ JSON format | ✅ JSON format | Both excellent |
| **Metrics** | ✅ Prometheus | ✅ Prometheus | Envoy has more metrics |
| **Distributed tracing** | ✅ OTLP | ✅ OTLP | Envoy more detailed spans |
| **Health checks** | ✅ Standard | ✅ Advanced | Envoy more options |

---

## Performance Comparison

### Resource Usage

**NGINX Gateway Fabric:**
- Controller: ~200-500MB RAM, 100-500m CPU
- Proxy pods: ~500MB-1GB RAM, 500m-2000m CPU
- Lightweight, efficient

**Envoy Gateway:**
- Controller: ~300-600MB RAM, 200-600m CPU
- Proxy pods: ~800MB-2GB RAM, 1000m-3000m CPU
- More resource intensive but more features

**Winner:** NGINX Gateway Fabric (lower resource footprint)

### Throughput

**NGINX Gateway Fabric:**
- Excellent HTTP/HTTPS throughput
- Battle-tested NGINX performance
- ~50K-100K req/s per pod (typical)

**Envoy Gateway:**
- Excellent HTTP/HTTPS throughput
- Very good gRPC performance
- ~40K-80K req/s per pod (typical)

**Winner:** NGINX Gateway Fabric (slight edge for HTTP)

### Latency

**NGINX Gateway Fabric:**
- p50: ~1-2ms added latency
- p99: ~5-10ms added latency
- Very consistent

**Envoy Gateway:**
- p50: ~2-3ms added latency
- p99: ~10-15ms added latency
- Slightly higher variance

**Winner:** NGINX Gateway Fabric (lower latency)

**Note:** In practice, these differences are minimal and won't be noticeable for most applications.

---

## Operational Complexity

### Day 1: Installation & Setup

**NGINX Gateway Fabric:**
- Install time: 5-10 minutes
- Configuration: Familiar NGINX concepts
- Learning curve: 1-2 days
- **Effort:** ⭐⭐⭐⭐⭐ Easy

**Envoy Gateway:**
- Install time: 5-10 minutes
- Configuration: New Envoy concepts
- Learning curve: 1-2 weeks
- **Effort:** ⭐⭐⭐ Moderate

### Day 2: Operations & Troubleshooting

**NGINX Gateway Fabric:**
```bash
# Familiar NGINX commands
kubectl exec nginx-gateway-pod -- nginx -T
kubectl exec nginx-gateway-pod -- nginx -s reload

# Familiar error messages
# "upstream timed out"
# "broken pipe"
# "too many open files"
```

**Troubleshooting:** ⭐⭐⭐⭐⭐ Easy for NGINX users

**Envoy Gateway:**
```bash
# Envoy-specific commands
kubectl exec envoy-pod -- curl localhost:19000/config_dump
kubectl exec envoy-pod -- curl localhost:19000/stats

# Different error messages
# "cluster not found"
# "no healthy upstream"
# "upstream connect error"
```

**Troubleshooting:** ⭐⭐⭐ Requires Envoy knowledge

---

## Migration Effort

### From NGINX Ingress Controller

**To NGINX Gateway Fabric:**
- Time: 4-5 weeks
- Annotation mapping: Straightforward
- Team training: Minimal
- Risk: Low
- **Total Effort:** ⭐⭐⭐⭐⭐ Easy

**To Envoy Gateway:**
- Time: 7-11 weeks
- Annotation mapping: Requires learning
- Team training: 1-2 weeks
- Risk: Medium
- **Total Effort:** ⭐⭐⭐ Moderate

### Between Gateway API Implementations

**NGINX Gateway Fabric → Envoy Gateway:**
- Time: 1-2 weeks
- HTTPRoutes: No changes (portable!)
- Policies: Need conversion
- **Total Effort:** ⭐⭐⭐⭐ Easy (thanks to Gateway API!)

---

## Cost Analysis

### Infrastructure Costs

**NGINX Gateway Fabric:**
- Lower resource requirements
- Fewer pods needed for same traffic
- **Monthly cost (estimated):** Lower

**Envoy Gateway:**
- Higher resource requirements
- May need more pods
- **Monthly cost (estimated):** 20-30% higher

### Operational Costs

**NGINX Gateway Fabric:**
- Less training needed
- Faster troubleshooting
- Lower support overhead
- **Team hours saved:** Significant for NGINX teams

**Envoy Gateway:**
- More training required
- Longer troubleshooting time initially
- Higher learning investment
- **Team hours saved:** Long-term benefits for service mesh

---

## Future-Proofing

### Service Mesh Integration

**NGINX Gateway Fabric:**
- ⚠️ No built-in service mesh
- Can integrate with Istio/Linkerd but separate data planes
- Good for ingress-only use cases

**Envoy Gateway:**
- ✅ Unified data plane with Istio
- ✅ Easy path to service mesh adoption
- ✅ Consistent Envoy everywhere
- Better for service mesh future

### Community & Ecosystem

**NGINX Gateway Fabric:**
- Backed by F5/NGINX Inc
- Large NGINX community applies
- Mature ecosystem
- **Longevity:** ⭐⭐⭐⭐⭐ Strong

**Envoy Gateway:**
- CNCF project
- Growing community
- Modern, cloud-native ecosystem
- **Longevity:** ⭐⭐⭐⭐⭐ Strong

---

## Real-World Scenarios

### Scenario 1: Pure API Gateway

**Requirements:**
- HTTP/HTTPS routing
- Path rewriting
- CORS
- Basic rate limiting
- Low latency

**Recommendation:** ✅ **NGINX Gateway Fabric**
- Lower latency
- Lower resource usage
- Easier operations
- Meets all requirements

### Scenario 2: Microservices with Service Mesh Plans

**Requirements:**
- API gateway today
- Service mesh in 6-12 months
- mTLS between services
- Advanced traffic management

**Recommendation:** ✅ **Envoy Gateway**
- Unified data plane
- Easier service mesh adoption
- Advanced features ready
- Worth the learning investment

### Scenario 3: Your Current Situation

**Requirements:**
- Migrate from NGINX Ingress
- Large headers (128KB)
- CORS for multiple services
- OpenTelemetry to Grafana
- Team familiar with NGINX
- NodePort + TargetGroupBinding
- No immediate service mesh plans

**Recommendation:** ✅ **NGINX Gateway Fabric**

**Rationale:**
1. ⭐⭐⭐⭐⭐ Fastest migration path (4-5 weeks vs 7-11 weeks)
2. ⭐⭐⭐⭐⭐ Team already knows NGINX
3. ⭐⭐⭐⭐⭐ Lower operational complexity
4. ✅ Meets all technical requirements
5. ✅ Lower resource costs
6. ✅ Gateway API gives you flexibility to switch to Envoy later if needed (1-2 weeks migration)

---

## Summary Recommendation

### Choose NGINX Gateway Fabric if:
- ✅ Currently using NGINX Ingress Controller
- ✅ Team is familiar with NGINX
- ✅ Want fastest migration path
- ✅ Need lower operational complexity
- ✅ Don't need advanced traffic management
- ✅ No service mesh plans in next 12 months
- ✅ Want lower resource usage

### Choose Envoy Gateway if:
- ✅ Planning service mesh adoption (6-12 months)
- ✅ Need advanced traffic management (mirroring, A/B testing)
- ✅ Want richer observability
- ✅ Have time for learning curve (2-3 weeks)
- ✅ Need JWT validation, mTLS
- ✅ Team wants Envoy expertise
- ✅ Not currently using NGINX Ingress

### For Your Situation: NGINX Gateway Fabric ✅

**Why:**
1. You're currently on NGINX Ingress
2. Fastest migration (4-5 weeks)
3. Team knows NGINX already
4. Meets all your requirements
5. Gateway API lets you switch to Envoy later if needed (1-2 week migration!)

**Path Forward:**
1. Migrate to NGINX Gateway Fabric now (4-5 weeks)
2. Evaluate in 6-12 months: Do you need Envoy features?
3. If yes: Migrate to Envoy Gateway (1-2 weeks)
4. If no: Stay on NGINX Gateway Fabric

**Best of both worlds:** Get the easy migration now, keep options open for later!

---

## Testing Both (Your Current Approach)

**Your Plan:** Test Envoy Gateway in parallel ✅ Excellent approach!

**Benefits:**
- Real-world validation
- Compare actual performance
- Team learns both
- Make informed decision

**Timeline:**
- Install Envoy Gateway: 1 day
- Test all features: 1 week
- Performance testing: 1 week
- Make decision: After 2-4 weeks of testing

**Recommendation:** Proceed with testing, but likely conclusion will be NGINX Gateway Fabric for your use case.

---

## Quick Reference: Side-by-Side

| Aspect | NGINX | Envoy | Your Need |
|--------|-------|-------|-----------|
| Migration time | 4-5 weeks | 7-11 weeks | Faster is better ✓ |
| Learning curve | Minimal | 2-3 weeks | Team knows NGINX ✓ |
| Large headers | ✅ Easy | ✅ Complex | Works for both |
| CORS | ✅ Simple | ✅ More options | Simple is fine ✓ |
| OTEL | ✅ Familiar | ⚠️ Different | Less change ✓ |
| TargetGroupBinding | ✅ Same | ✅ Same | No difference |
| SSL passthrough | ✅ Native | ✅ Different | NGINX familiar ✓ |
| Troubleshooting | ✅ Familiar | ⚠️ New | Easier ops ✓ |
| Resource usage | ✅ Lower | ⚠️ Higher | Cost savings ✓ |
| Service mesh | ⚠️ Separate | ✅ Integrated | Not needed now |
| Advanced traffic | ⚠️ Limited | ✅ Full | Not needed now |

**Score: NGINX Gateway Fabric wins for your use case** 🏆
