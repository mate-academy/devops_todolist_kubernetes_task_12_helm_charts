{{/* Namespace name: chart name prefix + value from values.yaml */}}
{{- define "mysql.namespace" -}}
{{ .Chart.Name }}-{{ .Values.mysql.namespace }}
{{- end -}}
