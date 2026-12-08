# Template: scripts/generate-values.sh renders it to helm/generated/kps-scrape.yaml,
# replacing only ${APP_HOST} (the app hostname, e.g. expense.<domain>). The one hand-written scrape config of the stack:
# compare it in class with the Operator-generated serviceMonitor/... jobs.
#
# Relabel order for every blackbox job:
#   1. __address__   -> __param_target  (what to probe)
#   2. module label  -> __param_module  (how to probe)
#   3. __param_target -> instance       (readable instance label)
#   4. __address__ = the prober         (who scrapes; must be last)
prometheus:
  prometheusSpec:
    additionalScrapeConfigs:
      - job_name: blackbox-public
        metrics_path: /probe
        scrape_interval: 30s
        static_configs:
          - targets: ["https://${APP_HOST}/"]
            labels: { module: https_2xx, probe: alb }
          - targets: ["https://${APP_HOST}/api/health/ready"]
            labels: { module: https_2xx, probe: app_ready }
          - targets: ["http://${APP_HOST}/"]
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
