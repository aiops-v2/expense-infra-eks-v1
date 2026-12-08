# Drill 12: PrometheusRule with invalid PromQL

**Break:** `kubectl apply` a PrometheusRule whose expression does not parse.

**Expected:** the apply is **rejected** by the Prometheus Operator's validating admission
webhook (`prometheusOperator.admissionWebhooks.enabled: true`) with the PromQL parse error.
Nothing reaches Prometheus. Without the webhook the rule would be accepted and silently
fail to load: check Prometheus → Status → Rule health and the
`prometheus_rule_group_last_evaluation_timestamp_seconds` metric.

Locally, catch it even earlier: `promtool check rules <file>`.
