{{- define "pulse-api.name" -}}
{{- .Chart.Name -}}
{{- end -}}

{{- define "pulse-api.fullname" -}}
{{- if contains .Chart.Name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "pulse-api.labels" -}}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{ include "pulse-api.selectorLabels" . }}
app.kubernetes.io/version: {{ (.Values.image.tag | default .Chart.AppVersion) | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{- define "pulse-api.selectorLabels" -}}
app.kubernetes.io/name: {{ include "pulse-api.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}
