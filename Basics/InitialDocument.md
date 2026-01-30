# Gateway API Controller Comparison for Migration from NGINX Ingress

## Executive Summary

Based on your heavy reliance on NGINX-specific annotations and custom configurations, here's the ranking:

**1. NGINX Gateway Fabric** ⭐⭐⭐⭐⭐
**2. Envoy Gateway** ⭐⭐⭐⭐
**3. Traefik** ⭐⭐⭐
**4. Other Options** (Istio, Kong, etc.) ⭐⭐

---

## Option 1: NGINX Gateway Fabric ⭐⭐⭐⭐⭐

### Pros:
✅ **Easiest Migration Path** - Built by same team (NGINX/F5)
✅ **Annotation Compatibility** - Many NGINX annotations work or have direct equivalents
✅ **Familiar Architecture** - Same underlying NGINX data plane
✅ **Minimal Learning Curve** - Team already knows NGINX
✅ **Custom Configuration** - Supports custom NGINX config via filters
✅ **Performance** - Same NGINX performance you're used to
✅ **OpenTelemetry** - Native support (you're already using this)

### Cons:
❌ Still relatively new (GA in 2024)
❌ Some advanced NGINX features not yet supported
❌ Smaller community compared to Envoy

### Migration Complexity: 🟢 LOW (6-8 weeks)

### Your Annotations Support:

| Annotation | Support | Migration Path |
|------------|---------|----------------|
| `backend-protocol=HTTPS` | ✅ Native | Use BackendTLSPolicy |
| `configuration-snippet` | ⚠️ Limited | Use ExtensionRef/Filters |
| `rewrite-target` | ✅ Native | Use HTTPRoute filters |
| `ssl-passthrough` | ✅ Native | Use TLSRoute |
| `ssl-redirect` | ✅ Native | HTTPRoute redirect filter |
| `cors-allow-*` | ✅ Native | HTTPRoute filters |
| OpenTelemetry | ✅ Native | Direct support |
| Custom headers | ✅ Native | HTTPRoute filters |

### Example Migration:

**Before (NGINX Ingress):**
```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  annotations:
    nginx.ingress.kubernetes.io/rewrite-target: /$2
    nginx.ingress.kubernetes.io/ssl-redirect: "true"
    nginx.ingress.kubernetes.io/backend-protocol: HTTPS
```

**After (NGINX Gateway Fabric):**
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: my-route
spec:
  parentRefs:
  - name: my-gateway
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /api
    filters:
    - type: URLRewrite
      urlRewrite:
        path:
          type: ReplacePrefixMatch
          replacePrefixMatch: /
    backendRefs:
    - name: my-service
      port: 443
---
apiVersion: gateway.networking.k8s.io/v1alpha2
kind: BackendTLSPolicy
metadata:
  name: backend-tls
spec:
  targetRef:
    name: my-service
  tls:
    wellKnownCACerts: System
```

---

## Option 2: Envoy Gateway ⭐⭐⭐⭐

### Pros:
✅ **CNCF Project** - Strong community backing
✅ **Modern Architecture** - Cloud-native design
✅ **Feature Rich** - Extensive Gateway API support
✅ **Extensibility** - Via EnvoyProxy resource
✅ **Performance** - Excellent performance at scale
✅ **Production Ready** - Used by major companies
✅ **Active Development** - Rapid feature additions

### Cons:
❌ **Different Data Plane** - Not NGINX, steeper learning curve
❌ **Configuration Syntax** - EnvoyFilter is complex
❌ **No Direct Annotation Mapping** - Must translate to Gateway API
❌ **Custom Config** - Requires learning Envoy configuration

### Migration Complexity: 🟡 MEDIUM (10-14 weeks)

### Your Annotations Support:

| Annotation | Support | Migration Path |
|------------|---------|----------------|
| `backend-protocol=HTTPS` | ✅ Via Policy | BackendTLSPolicy |
| `configuration-snippet` | ⚠️ Complex | EnvoyPatchPolicy |
| `rewrite-target` | ✅ Native | HTTPRoute filters |
| `ssl-passthrough` | ✅ Native | TLSRoute passthrough |
| `ssl-redirect` | ✅ Native | HTTPRoute redirect |
| `cors-allow-*` | ✅ Native | SecurityPolicy |
| OpenTelemetry | ✅ Native | EnvoyProxy config |
| Custom headers | ✅ Native | HTTPRoute filters |

### Example Migration:

**CORS Configuration:**
```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
metadata:
  name: cors-policy
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: my-route
  cors:
    allowOrigins:
    - "https://merchantfraud-fesp-uk.finfis.com"
    allowMethods:
    - GET
    - POST
    - PUT
    - DELETE
    - OPTIONS
    allowHeaders:
    - Authorization
    - Content-Type
```

**Custom Configuration (complex):**
```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyPatchPolicy
metadata:
  name: custom-config
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: Gateway
    name: my-gateway
  type: JSONPatch
  jsonPatches:
  - type: "type.googleapis.com/envoy.config.listener.v3.Listener"
    name: "listener"
    operation:
      op: add
      path: "/filter_chains/0/filters/0/typed_config/http_filters/-"
      value:
        # Complex Envoy filter config here
```

---

## Option 3: Traefik ⭐⭐⭐

### Pros:
✅ **Easy to Use** - Simple configuration
✅ **Built-in Dashboard** - Great for debugging
✅ **Dynamic Config** - Hot reload without restart
✅ **Middleware** - Powerful middleware system
✅ **Docker/K8s Native** - Good ecosystem integration

### Cons:
❌ **Different Paradigm** - Middleware vs annotations
❌ **Performance** - Slightly lower than NGINX/Envoy
❌ **Complex Annotations** - Many features need CRDs
❌ **Learning Curve** - Different mental model

### Migration Complexity: 🟡 MEDIUM (10-12 weeks)

### Your Annotations Support:

| Annotation | Support | Migration Path |
|------------|---------|----------------|
| `backend-protocol=HTTPS` | ✅ Via Middleware | ServersTransport |
| `configuration-snippet` | ❌ Not Supported | Must use Middleware |
| `rewrite-target` | ✅ Via Middleware | HTTPRoute + Middleware |
| `ssl-passthrough` | ✅ Native | TLSRoute passthrough |
| `ssl-redirect` | ✅ Via Middleware | RedirectScheme middleware |
| `cors-allow-*` | ✅ Via Middleware | CORS middleware |
| OpenTelemetry | ✅ Native | Built-in support |
| Custom headers | ✅ Via Middleware | Headers middleware |

---

## 📊 Feature Comparison Matrix

| Feature | NGINX Gateway Fabric | Envoy Gateway | Traefik |
|---------|---------------------|---------------|---------|
| **Migration Effort** | 🟢 Low | 🟡 Medium | 🟡 Medium |
| **NGINX Annotation Compat** | 🟢 High | 🟡 Medium | 🔴 Low |
| **Performance** | 🟢 Excellent | 🟢 Excellent | 🟡 Good |
| **Maturity** | 🟡 New | 🟢 Mature | 🟢 Mature |
| **Community** | 🟡 Growing | 🟢 Large | 🟢 Large |
| **Custom Config** | 🟢 Easy | 🔴 Complex | 🟡 Medium |
| **OpenTelemetry** | 🟢 Native | 🟢 Native | 🟢 Native |
| **Learning Curve** | 🟢 Low | 🔴 High | 🟡 Medium |
| **Enterprise Support** | 🟢 F5/NGINX | 🟡 Various | 🟢 Traefik Labs |
| **Gateway API Coverage** | 🟡 Growing | 🟢 Complete | 🟡 Good |

---

## 💰 Cost Comparison

### NGINX Gateway Fabric:
- **Open Source**: Free
- **NGINX Plus**: ~$2,500/instance/year (optional)
- **Support**: Available from F5

### Envoy Gateway:
- **Open Source**: Free
- **Commercial**: Various vendors (Tetrate, Solo.io)
- **Support**: Community or paid

### Traefik:
- **Open Source**: Free
- **Enterprise**: ~$20/node/month
- **Support**: Traefik Labs

---

## 🔧 Migration Strategy Recommendation

### Phase 1: Preparation (2-3 weeks)
1. Audit all current NGINX annotations
2. Map annotations to Gateway API equivalents
3. Set up test cluster with chosen gateway
4. Create migration templates/tools

### Phase 2: Pilot (3-4 weeks)
1. Migrate 1-2 non-critical services
2. Validate functionality
3. Performance testing
4. Team training

### Phase 3: Gradual Migration (8-12 weeks)
1. Migrate services by priority
2. Run parallel (old and new) for safety
3. Monitor and validate
4. Cutover service by service

### Phase 4: Cleanup (2-3 weeks)
1. Remove old NGINX ingress controller
2. Cleanup old resources
3. Documentation
4. Post-migration review

---

## 🎯 Specific Recommendations Based on Your Needs

### Choose NGINX Gateway Fabric if:
✅ You want the **easiest migration** with minimal disruption
✅ Your team is **comfortable with NGINX**
✅ You want to **reuse existing knowledge**
✅ You need **quick migration** (6-8 weeks)
✅ You value **annotation compatibility**

### Choose Envoy Gateway if:
✅ You want a **modern, cloud-native** solution
✅ You're willing to invest in **learning** Envoy
✅ You need **advanced features** and extensibility
✅ You have **12-16 weeks** for migration
✅ You want **CNCF-backed** project

### Choose Traefik if:
✅ You value **ease of use** over performance
✅ You want a **great dashboard** for debugging
✅ You need **simple dynamic configuration**
✅ You have **medium complexity** requirements

---

## 📝 Migration Mapping Examples

### Your Dashboard Ingress:

**Current:**
```yaml
annotations:
  nginx.ingress.kubernetes.io/backend-protocol: HTTPS
  nginx.ingress.kubernetes.io/configuration-snippet: |
    rewrite ^(/dashboard)$ $1/ redirect;
  nginx.ingress.kubernetes.io/rewrite-target: /$2
  nginx.ingress.kubernetes.io/ssl-passthrough: "true"
  nginx.ingress.kubernetes.io/ssl-redirect: "true"
```

**NGINX Gateway Fabric:**
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: dashboard
spec:
  parentRefs:
  - name: nginx-gateway
  hostnames:
  - dashboard.example.com
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /dashboard
    filters:
    - type: URLRewrite
      urlRewrite:
        path:
          type: ReplacePrefixMatch
          replacePrefixMatch: /
    - type: RequestRedirect  # For the redirect snippet
      requestRedirect:
        path:
          type: ReplaceFullPath
          replaceFullPath: /dashboard/
        statusCode: 302
    backendRefs:
    - name: dashboard-service
      port: 443
---
apiVersion: gateway.networking.k8s.io/v1alpha2
kind: BackendTLSPolicy
metadata:
  name: dashboard-tls
spec:
  targetRef:
    name: dashboard-service
  tls:
    wellKnownCACerts: System
```

**Envoy Gateway:**
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: dashboard
spec:
  parentRefs:
  - name: envoy-gateway
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /dashboard
    filters:
    - type: URLRewrite
      urlRewrite:
        path:
          type: ReplacePrefixMatch
          replacePrefixMatch: /
    backendRefs:
    - name: dashboard-service
      port: 443
---
apiVersion: gateway.networking.k8s.io/v1alpha2
kind: BackendTLSPolicy
metadata:
  name: dashboard-tls
spec:
  targetRef:
    name: dashboard-service
  tls:
    wellKnownCACerts: System
---
# For the redirect snippet, you'd need EnvoyPatchPolicy (complex)
```

### Your CORS Configuration:

**Current:**
```yaml
annotations:
  nginx.ingress.kubernetes.io/cors-allow-headers: Authorization, Content-Type
  nginx.ingress.kubernetes.io/cors-allow-methods: GET, POST, PUT, DELETE, OPTIONS
  nginx.ingress.kubernetes.io/cors-allow-origin: https://merchantfraud-fesp-uk.finfis.com
```

**NGINX Gateway Fabric:**
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: merchantfraud-boarding
spec:
  parentRefs:
  - name: nginx-gateway
  rules:
  - filters:
    - type: ResponseHeaderModifier
      responseHeaderModifier:
        add:
        - name: Access-Control-Allow-Origin
          value: https://merchantfraud-fesp-uk.finfis.com
        - name: Access-Control-Allow-Methods
          value: GET, POST, PUT, DELETE, OPTIONS
        - name: Access-Control-Allow-Headers
          value: Authorization, Content-Type
    backendRefs:
    - name: boarding-service
      port: 80
```

**Envoy Gateway:**
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: merchantfraud-boarding
spec:
  parentRefs:
  - name: envoy-gateway
  rules:
  - backendRefs:
    - name: boarding-service
      port: 80
---
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
metadata:
  name: cors-policy
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: merchantfraud-boarding
  cors:
    allowOrigins:
    - "https://merchantfraud-fesp-uk.finfis.com"
    allowMethods:
    - GET
    - POST
    - PUT
    - DELETE
    - OPTIONS
    allowHeaders:
    - Authorization
    - Content-Type
```

---

## 🚀 Final Recommendation

**Go with NGINX Gateway Fabric**

### Reasoning:
1. **Lowest Risk** - Familiar technology, same data plane
2. **Fastest Migration** - 6-8 weeks vs 12-16 weeks
3. **Team Knowledge** - Leverage existing NGINX expertise
4. **Cost Effective** - Minimal training required
5. **Annotation Support** - Best compatibility with current setup
6. **Future Proof** - Gateway API compliant, can switch later if needed

### Migration Timeline:
- **Week 1-2**: Setup, testing, team training
- **Week 3-4**: Pilot with 2-3 services
- **Week 5-6**: Migrate 50% of services
- **Week 7-8**: Complete migration, cleanup

### Quick Wins:
- Reuse most NGINX knowledge
- Similar performance characteristics
- Minimal application changes
- Gradual migration possible
- Fallback to NGINX Ingress if needed

---

## 📚 Resources

### NGINX Gateway Fabric:
- Docs: https://docs.nginx.com/nginx-gateway-fabric/
- GitHub: https://github.com/nginxinc/nginx-gateway-fabric
- Migration Guide: https://docs.nginx.com/nginx-gateway-fabric/installation/migration/

### Envoy Gateway:
- Docs: https://gateway.envoyproxy.io/
- GitHub: https://github.com/envoyproxy/gateway
- Getting Started: https://gateway.envoyproxy.io/latest/user/quickstart/

### Traefik:
- Docs: https://doc.traefik.io/traefik/providers/kubernetes-gateway/
- GitHub: https://github.com/traefik/traefik
- Migration: https://doc.traefik.io/traefik/migration/

### Gateway API:
- Official Docs: https://gateway-api.sigs.k8s.io/
- Implementations: https://gateway-api.sigs.k8s.io/implementations/