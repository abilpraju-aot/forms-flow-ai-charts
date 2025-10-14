{{/*
Expand the name of the chart.
*/}}
{{- define "postgresql-patroni.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "postgresql-patroni.fullname" -}}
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
{{- define "postgresql-patroni.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "postgresql-patroni.labels" -}}
helm.sh/chart: {{ include "postgresql-patroni.chart" . }}
{{ include "postgresql-patroni.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "postgresql-patroni.selectorLabels" -}}
app.kubernetes.io/name: {{ include "postgresql-patroni.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Patroni specific labels
*/}}
{{- define "postgresql-patroni.patroniLabels" -}}
{{ include "postgresql-patroni.selectorLabels" . }}
cluster-name: {{ .Values.patroni.scope }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "postgresql-patroni.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "postgresql-patroni.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
etcd fullname
*/}}
{{- define "postgresql-patroni.etcd.fullname" -}}
{{- printf "%s-etcd" (include "postgresql-patroni.fullname" .) }}
{{- end }}

{{/*
etcd service name
*/}}
{{- define "postgresql-patroni.etcd.serviceName" -}}
{{- printf "%s-etcd" (include "postgresql-patroni.fullname" .) }}
{{- end }}

{{/*
PostgreSQL service name
*/}}
{{- define "postgresql-patroni.serviceName" -}}
{{- include "postgresql-patroni.fullname" . }}
{{- end }}

{{/*
Get the PostgreSQL secret name
*/}}
{{- define "postgresql-patroni.secretName" -}}
{{- printf "%s-secret" (include "postgresql-patroni.fullname" .) }}
{{- end }}

