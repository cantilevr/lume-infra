{{- define "lume-cellar.labels" -}}
app.kubernetes.io/name: lume-cellar
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "lume-cellar.selector" -}}
app.kubernetes.io/name: lume-cellar
{{- end }}
