# k6 inside the cluster. Traffic leaves through the NAT gateway and comes back
# in through the ALB, so it exercises the whole public path (DNS, TLS, ALB,
# target group, nginx, backend, MySQL).
#
# Only ${DOMAIN} and ${PROFILE} are substituted:
#   kubectl -n expense create configmap k6-script --from-file=monitoring/loadtest/expense-load.js \
#     --dry-run=client -o yaml | kubectl apply -f -
#   PROFILE=smoke envsubst '$DOMAIN $PROFILE' < monitoring/loadtest/k6-job.yaml.tpl | kubectl apply -f -
#   kubectl -n expense logs -f job/k6-smoke
# PROFILE: smoke | steady | spike | mixed. A finished Job is deleted after 10
# minutes; to re-run the same profile sooner: kubectl -n expense delete job k6-<profile>.
apiVersion: batch/v1
kind: Job
metadata:
  name: k6-${PROFILE}
  namespace: expense
  labels:
    app.kubernetes.io/name: k6
    app.kubernetes.io/part-of: expense
spec:
  backoffLimit: 0
  ttlSecondsAfterFinished: 600
  template:
    metadata:
      labels:
        app.kubernetes.io/name: k6
        app.kubernetes.io/part-of: expense
    spec:
      restartPolicy: Never
      containers:
        - name: k6
          image: grafana/k6:2.4.0
          args: [run, -e, BASE_URL=https://expense.${DOMAIN}, -e, PROFILE=${PROFILE}, /scripts/expense-load.js]
          resources:
            requests: {cpu: 100m, memory: 128Mi}
          volumeMounts:
            - name: script
              mountPath: /scripts
              readOnly: true
      volumes:
        - name: script
          configMap:
            name: k6-script
