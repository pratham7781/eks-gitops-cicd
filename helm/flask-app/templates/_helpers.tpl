{{/*
_helpers.tpl - reusable snippets ("functions") used by the other templates.
Files starting with "_" are not rendered as Kubernetes objects themselves.
*/}}

{{/* Short name of the app, e.g. "flask-app" (max 63 chars = Kubernetes limit). */}}
{{- define "flask-app.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/* Name used for every object (Deployment, Service, Ingress, HPA). */}}
{{- define "flask-app.fullname" -}}
{{- include "flask-app.name" . }}
{{- end }}

{{/* Standard labels on every object - like name tags at a conference. */}}
{{- define "flask-app.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{ include "flask-app.selectorLabels" . }}
app.kubernetes.io/version: {{ .Values.image.tag | toString | trunc 63 | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels: how the Deployment and Service FIND their pods.
These must never change after the first deploy (Kubernetes forbids it).
*/}}
{{- define "flask-app.selectorLabels" -}}
app.kubernetes.io/name: {{ include "flask-app.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/* Name of the ServiceAccount the pods run as (must match the Pod Identity association). */}}
{{- define "flask-app.serviceAccountName" -}}
{{- default (include "flask-app.fullname" .) .Values.serviceAccount.name }}
{{- end }}
