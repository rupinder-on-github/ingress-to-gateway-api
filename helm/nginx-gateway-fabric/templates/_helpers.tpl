{{/*
Expand the name of the chart.
*/}}
{{- define "nginx-gateway-fabric.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "nginx-gateway-fabric.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "nginx-gateway-fabric.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "nginx-gateway-fabric.labels" -}}
helm.sh/chart: {{ include "nginx-gateway-fabric.chart" . }}
{{ include "nginx-gateway-fabric.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "nginx-gateway-fabric.selectorLabels" -}}
app.kubernetes.io/name: {{ include "nginx-gateway-fabric.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "nginx-gateway-fabric.serviceAccountName" -}}
{{- if .Values.nginxGatewayFabric.serviceAccount.create }}
{{- default (include "nginx-gateway-fabric.fullname" .) .Values.nginxGatewayFabric.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.nginxGatewayFabric.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
OTEL collector endpoint
*/}}
{{- define "nginx-gateway-fabric.otelEndpoint" -}}
{{- .Values.opentelemetry.collectorEndpoint }}
{{- end }}

{{/*
Gateway name
*/}}
{{- define "nginx-gateway-fabric.gatewayName" -}}
{{- if .Values.migration.parallelMode }}
{{- printf "%s%s" .Values.gateway.name .Values.migration.resourceSuffix }}
{{- else }}
{{- .Values.gateway.name }}
{{- end }}
{{- end }}

{{/*
Generate CORS response headers
*/}}
{{- define "nginx-gateway-fabric.corsHeaders" -}}
{{- if .cors.enabled }}
- name: Access-Control-Allow-Origin
  value: {{ .cors.allowOrigin | quote }}
- name: Access-Control-Allow-Methods
  value: {{ .cors.allowMethods | quote }}
- name: Access-Control-Allow-Headers
  value: {{ .cors.allowHeaders | quote }}
- name: Access-Control-Max-Age
  value: {{ .cors.maxAge | quote }}
{{- end }}
{{- end }}
