# The one HAND-WRITTEN scrape config of the stack (compare it in class with the
# Operator-generated serviceMonitor/... jobs). A plain list of scrape configs:
# the format the Operator expects in an additional-scrape-configs Secret.
#
# Only ${DOMAIN} is substituted. Always pass the variable list, so envsubst
# leaves every other $ alone:
#   envsubst '$DOMAIN' < monitoring/scrape/blackbox-jobs.yaml.tpl > /tmp/blackbox-jobs.yaml
#   kubectl -n monitoring create secret generic additional-scrape-configs \
#     --from-file=blackbox-jobs.yaml=/tmp/blackbox-jobs.yaml --dry-run=client -o yaml | kubectl apply -f -
#
# Relabel order for every blackbox job:
#   1. __address__    -> __param_target  (what to probe)
#   2. module label   -> __param_module  (how to probe)
#   3. __param_target -> instance        (readable instance label)
#   4. __address__ = the prober          (who scrapes; must be last)
- job_name: blackbox-public
  metrics_path: /probe
  scrape_interval: 30s
  static_configs:
    - targets: ["https://expense.${DOMAIN}/"]
      labels: { module: https_2xx, probe: alb }
    - targets: ["https://expense.${DOMAIN}/api/health/ready"]
      labels: { module: https_2xx, probe: app_ready }
    - targets: ["http://expense.${DOMAIN}/"]
      labels: { module: http_redirects_to_https, probe: alb_redirect }
  relabel_configs:
    - source_labels: [__address__]
      target_label: __param_target
    - source_labels: [module]
      target_label: __param_module
    - source_labels: [__param_target]
      target_label: instance
    - target_label: __address__
      replacement: blackbox-exporter.monitoring.svc:9115

- job_name: blackbox-internal
  metrics_path: /probe
  scrape_interval: 30s
  static_configs:
    - targets: ["http://backend.expense.svc:8080/api/health/ready"]
      labels: { module: http_2xx_internal, probe: backend_svc }
    - targets: ["mysql.expense.svc:3306"]
      labels: { module: tcp_connect, probe: mysql_tcp }
  relabel_configs:
    - source_labels: [__address__]
      target_label: __param_target
    - source_labels: [module]
      target_label: __param_module
    - source_labels: [__param_target]
      target_label: instance
    - target_label: __address__
      replacement: blackbox-exporter.monitoring.svc:9115
