{{- define "lume-api.labels" -}}
app.kubernetes.io/name: lume-api
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "lume-api.selector" -}}
app.kubernetes.io/name: lume-api
{{- end }}
