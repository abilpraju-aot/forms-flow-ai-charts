{{/*
Expand the name of the chart.
*/}}
{{- define "forms-flow-ai.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "forms-flow-ai.fullname" -}}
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
{{- define "forms-flow-ai.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "forms-flow-ai.labels" -}}
helm.sh/chart: {{ include "forms-flow-ai.chart" . }}
{{ include "forms-flow-ai.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "forms-flow-ai.selectorLabels" -}}
app.kubernetes.io/name: {{ include "forms-flow-ai.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}


{{/* Fullname suffixed with redis-exporter */}}
{{- define "forms-flow-ai.redisExporter.fullname" -}}
{{- printf "redis-exporter"
 -}}
{{- end -}}

{{/*
Return the proper redisExporter image name
*/}}
{{- define "forms-flow-ai.redisExporter.image" -}}
{{- include "common.images.image" ( dict "imageRoot" .Values.redisExporter.image "global" .Values.global ) -}}
{{- end -}}
{{/*
Labels for redis-exporter
*/}}
{{- define "forms-flow-ai.redisExporter.labels" -}}
{{- include "common.labels.standard" ( dict "customLabels" .Values.commonLabels "context" $ ) }}
app.kubernetes.io/component: redis-exporter
{{- end -}}

{{- define "imagePullSecret" }}
{{- printf "{\"auths\": {\"%s\": {\"auth\": \"%s\"}}}" .Values.imageCredentials.registry (printf "%s:%s" .Values.imageCredentials.username .Values.imageCredentials.password | b64enc) | b64enc }}
{{- end }}

{{/*
PostgreSQL Helpers
*/}}
{{- define "forms-flow-ai.postgresql.fullname" -}}
{{- if .Values.postgresql-ha.fullnameOverride -}}
{{- .Values.postgresql-ha.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-postgresql" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "forms-flow-ai.postgresql.serviceName" -}}
{{- printf "%s" (include "forms-flow-ai.postgresql.fullname" .) -}}
{{- end -}}

{{- define "forms-flow-ai.postgresql.primaryService" -}}
{{- printf "%s-primary" (include "forms-flow-ai.postgresql.fullname" .) -}}
{{- end -}}

{{- define "forms-flow-ai.postgresql.readService" -}}
{{- printf "%s-read" (include "forms-flow-ai.postgresql.fullname" .) -}}
{{- end -}}

{{- define "forms-flow-ai.postgresql.isSingleInstance" -}}
{{- if or (eq .Values.postgresql-ha.architecture "standalone") (le (.Values.postgresql-ha.postgresql.replicaCount | int) 1) -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{- define "forms-flow-ai.postgresql.image" -}}
{{- printf "%s/%s:%s" .Values.postgresql-ha.postgresql.image.registry .Values.postgresql-ha.postgresql.image.repository .Values.postgresql-ha.postgresql.image.tag -}}
{{- end -}}

{{/*
Pgpool Helpers
*/}}
{{- define "forms-flow-ai.pgpool.fullname" -}}
{{- printf "%s-pgpool" (include "forms-flow-ai.postgresql.fullname" .) -}}
{{- end -}}

{{- define "forms-flow-ai.pgpool.image" -}}
{{- printf "%s/%s:%s" .Values.postgresql-ha.pgpool.image.registry .Values.postgresql-ha.pgpool.image.repository .Values.postgresql-ha.pgpool.image.tag -}}
{{- end -}}

{{/*
MongoDB Helpers
*/}}
{{- define "forms-flow-ai.mongodb.fullname" -}}
{{- if .Values.mongodb.fullnameOverride -}}
{{- .Values.mongodb.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-mongodb" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "forms-flow-ai.mongodb.serviceName" -}}
{{- if .Values.mongodb.service.nameOverride -}}
{{- .Values.mongodb.service.nameOverride -}}
{{- else -}}
{{- include "forms-flow-ai.mongodb.fullname" . -}}
{{- end -}}
{{- end -}}

{{- define "forms-flow-ai.mongodb.isSingleInstance" -}}
{{- if or (eq .Values.mongodb.architecture "standalone") (le (.Values.mongodb.replicaCount | int) 1) -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{- define "forms-flow-ai.mongodb.image" -}}
{{- printf "%s/%s:%s" .Values.mongodb.image.registry .Values.mongodb.image.repository .Values.mongodb.image.tag -}}
{{- end -}}

{{- define "forms-flow-ai.mongodb.connectionString" -}}
{{- if eq (include "forms-flow-ai.mongodb.isSingleInstance" .) "true" -}}
{{- if .Values.mongodb.auth.enabled -}}
{{- if .Values.mongodb.ssl.enabled -}}
mongodb://{{ index .Values.mongodb.auth.usernames 0 }}:{{ index .Values.mongodb.auth.passwords 0 }}@{{ include "forms-flow-ai.mongodb.serviceName" . }}:{{ .Values.mongodb.service.ports.mongodb }}/{{ index .Values.mongodb.auth.databases 0 }}?ssl=true
{{- else -}}
mongodb://{{ index .Values.mongodb.auth.usernames 0 }}:{{ index .Values.mongodb.auth.passwords 0 }}@{{ include "forms-flow-ai.mongodb.serviceName" . }}:{{ .Values.mongodb.service.ports.mongodb }}/{{ index .Values.mongodb.auth.databases 0 }}
{{- end -}}
{{- else -}}
mongodb://{{ include "forms-flow-ai.mongodb.serviceName" . }}:{{ .Values.mongodb.service.ports.mongodb }}/{{ index .Values.mongodb.auth.databases 0 }}
{{- end -}}
{{- else -}}
{{- if .Values.mongodb.auth.enabled -}}
{{- if .Values.mongodb.ssl.enabled -}}
mongodb://{{ index .Values.mongodb.auth.usernames 0 }}:{{ index .Values.mongodb.auth.passwords 0 }}@{{ include "forms-flow-ai.mongodb.serviceName" . }}:{{ .Values.mongodb.service.ports.mongodb }}/{{ index .Values.mongodb.auth.databases 0 }}?ssl=true&replicaSet={{ .Values.mongodb.replicaSetName }}
{{- else -}}
mongodb://{{ index .Values.mongodb.auth.usernames 0 }}:{{ index .Values.mongodb.auth.passwords 0 }}@{{ include "forms-flow-ai.mongodb.serviceName" . }}:{{ .Values.mongodb.service.ports.mongodb }}/{{ index .Values.mongodb.auth.databases 0 }}?replicaSet={{ .Values.mongodb.replicaSetName }}
{{- end -}}
{{- else -}}
mongodb://{{ include "forms-flow-ai.mongodb.serviceName" . }}:{{ .Values.mongodb.service.ports.mongodb }}/{{ index .Values.mongodb.auth.databases 0 }}?replicaSet={{ .Values.mongodb.replicaSetName }}
{{- end -}}
{{- end -}}
{{- end -}}

