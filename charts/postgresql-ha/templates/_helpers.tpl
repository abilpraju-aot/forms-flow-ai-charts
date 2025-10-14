{{/*
Expand the name of the chart.
*/}}
{{- define "postgresql-ha.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "postgresql-ha.fullname" -}}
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
{{- define "postgresql-ha.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "postgresql-ha.labels" -}}
helm.sh/chart: {{ include "postgresql-ha.chart" . }}
{{ include "postgresql-ha.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "postgresql-ha.selectorLabels" -}}
app.kubernetes.io/name: {{ include "postgresql-ha.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Primary selector labels
*/}}
{{- define "postgresql-ha.primaryLabels" -}}
{{ include "postgresql-ha.selectorLabels" . }}
postgresql-role: primary
{{- end }}

{{/*
Replica selector labels
*/}}
{{- define "postgresql-ha.replicaLabels" -}}
{{ include "postgresql-ha.selectorLabels" . }}
postgresql-role: replica
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "postgresql-ha.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "postgresql-ha.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Return the appropriate apiVersion for PodDisruptionBudget
*/}}
{{- define "postgresql-ha.pdb.apiVersion" -}}
{{- if .Capabilities.APIVersions.Has "policy/v1/PodDisruptionBudget" -}}
{{- print "policy/v1" -}}
{{- else -}}
{{- print "policy/v1beta1" -}}
{{- end -}}
{{- end -}}

{{/*
Return PostgreSQL password
*/}}
{{- define "postgresql-ha.postgres-password" -}}
{{- if .Values.postgresql.password -}}
    {{- .Values.postgresql.password -}}
{{- else -}}
    {{- randAlphaNum 24 -}}
{{- end -}}
{{- end -}}

{{/*
Return replication password
*/}}
{{- define "postgresql-ha.replication-password" -}}
{{- if .Values.postgresql.replication.password -}}
    {{- .Values.postgresql.replication.password -}}
{{- else -}}
    {{- randAlphaNum 24 -}}
{{- end -}}
{{- end -}}

{{/*
Return the postgresql image
*/}}
{{- define "postgresql-ha.image" -}}
{{- $registryName := .Values.image.registry -}}
{{- $repositoryName := .Values.image.repository -}}
{{- $tag := .Values.image.tag | toString -}}
{{- printf "%s/%s:%s" $registryName $repositoryName $tag -}}
{{- end -}}

{{/*
Return the haproxy image
*/}}
{{- define "postgresql-ha.haproxy-image" -}}
{{- $registryName := .Values.haproxy.image.registry -}}
{{- $repositoryName := .Values.haproxy.image.repository -}}
{{- $tag := .Values.haproxy.image.tag | toString -}}
{{- printf "%s/%s:%s" $registryName $repositoryName $tag -}}
{{- end -}}
