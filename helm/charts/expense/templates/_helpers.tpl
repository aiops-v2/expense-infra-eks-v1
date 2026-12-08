{{/*
Labels on every object and pod. Usage:
  {{- include "expense.labels" (dict "name" "backend" "ctx" $) | nindent 4 }}
*/}}
{{- define "expense.labels" -}}
app.kubernetes.io/name: {{ .name }}
app.kubernetes.io/part-of: expense
app.kubernetes.io/managed-by: {{ .ctx.Release.Service }}
helm.sh/chart: {{ .ctx.Chart.Name }}-{{ .ctx.Chart.Version }}
{{- end -}}

{{/*
Selector labels: ONLY app.kubernetes.io/name. Selectors are immutable, so any
extra label here would break `helm upgrade` the day it changes.
*/}}
{{- define "expense.selectorLabels" -}}
app.kubernetes.io/name: {{ .name }}
{{- end -}}

{{/*
Image reference with a fix-it message when repository or tag is empty. Usage:
  image: {{ include "expense.image" (dict "name" "backend" "ctx" $) }}
*/}}
{{- define "expense.image" -}}
{{- $img := index .ctx.Values.images .name -}}
{{- $repo := required (printf "set images.%s.repository: --set images.%s.repository=<dockerhub-user>/expense-%s" .name .name .name) $img.repository -}}
{{- $tag := required (printf "set images.%s.tag: --set images.%s.tag=<tag>" .name .name) $img.tag -}}
{{ $repo }}:{{ $tag }}
{{- end -}}

{{/* The TargetGroupBinding ARN, required everywhere it is used. */}}
{{- define "expense.targetGroupArn" -}}
{{- required "set targetGroupArn: --set targetGroupArn=$TG_FRONTEND (Terraform output target_group_arns.frontend; on the workstation echo $TG_FRONTEND)" .Values.targetGroupArn -}}
{{- end -}}

{{- define "expense.imagePullSecrets" -}}
{{- with .Values.imagePullSecrets }}
imagePullSecrets:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end -}}
