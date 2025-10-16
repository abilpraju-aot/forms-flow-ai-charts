{{/*
Expand the name of the chart.
*/}}
{{- define "forms-flow-idm.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "forms-flow-idm.fullname" -}}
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
{{- define "forms-flow-idm.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "forms-flow-idm.labels" -}}
helm.sh/chart: {{ include "forms-flow-idm.chart" . }}
{{ include "forms-flow-idm.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "forms-flow-idm.selectorLabels" -}}
app.kubernetes.io/name: {{ include "forms-flow-idm.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
PostgreSQL Helpers
*/}}
{{- define "forms-flow-idm.postgresql.fullname" -}}
{{- if .Values.postgresql-ha.fullnameOverride -}}
{{- .Values.postgresql-ha.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-postgresql" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "forms-flow-idm.postgresql.serviceName" -}}
{{- printf "%s" (include "forms-flow-idm.postgresql.fullname" .) -}}
{{- end -}}

{{- define "forms-flow-idm.postgresql.primaryService" -}}
{{- printf "%s-primary" (include "forms-flow-idm.postgresql.fullname" .) -}}
{{- end -}}

{{- define "forms-flow-idm.postgresql.readService" -}}
{{- printf "%s-read" (include "forms-flow-idm.postgresql.fullname" .) -}}
{{- end -}}

{{- define "forms-flow-idm.postgresql.isSingleInstance" -}}
{{- if or (eq .Values.postgresql-ha.architecture "standalone") (le (.Values.postgresql-ha.postgresql.replicaCount | int) 1) -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{- define "forms-flow-idm.postgresql.image" -}}
{{- printf "%s/%s:%s" .Values.postgresql-ha.postgresql.image.registry .Values.postgresql-ha.postgresql.image.repository .Values.postgresql-ha.postgresql.image.tag -}}
{{- end -}}

{{/*
Pgpool Helpers
*/}}
{{- define "forms-flow-idm.pgpool.fullname" -}}
{{- printf "%s-pgpool" (include "forms-flow-idm.postgresql.fullname" .) -}}
{{- end -}}

{{- define "forms-flow-idm.pgpool.image" -}}
{{- printf "%s/%s:%s" .Values.postgresql-ha.pgpool.image.registry .Values.postgresql-ha.pgpool.image.repository .Values.postgresql-ha.pgpool.image.tag -}}
{{- end -}}

{{/*
Keycloak Helpers
*/}}
{{- define "forms-flow-idm.keycloak.fullname" -}}
{{- printf "%s-keycloak" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "forms-flow-idm.keycloak.image" -}}
{{- printf "%s/%s:%s" .Values.keycloak.image.registry .Values.keycloak.image.repository .Values.keycloak.image.tag -}}
{{- end -}}

{{- define "forms-flow-idm.keycloak.isClusteredMode" -}}
{{- if and (gt (.Values.keycloak.replicas | int) 1) (eq .Values.keycloak.architecture "clustered") -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{- define "forms-flow-idm.keycloak.dbHost" -}}
{{- if .Values.keycloak.postgresql.enabled -}}
{{- printf "%s" (include "forms-flow-idm.postgresql.serviceName" .) -}}
{{- else -}}
{{- .Values.keycloak.externalDatabase.host -}}
{{- end -}}
{{- end -}}
