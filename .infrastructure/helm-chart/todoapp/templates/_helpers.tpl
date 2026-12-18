{{/* Namespace name: chart name prefix + value from values.yaml */}}
{{- define "todoapp.namespace" -}}
{{ .Chart.Name }}-{{ .Values.todoapp.namespace }}
{{- end -}}
