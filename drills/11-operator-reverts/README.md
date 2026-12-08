# Drill 11: Edit the Prometheus StatefulSet by hand

**Break:** change `--storage.tsdb.retention.time` directly on the StatefulSet.

**Expected:** within seconds the Prometheus Operator overwrites it back to `7d`. The
StatefulSet is *generated* from the `Prometheus` custom resource, which Helm renders from
`helm/values/kps.yaml`. The chain is values → `Prometheus` CR → StatefulSet: change it at
the top.

**Find the cause:**

```bash
kubectl -n monitoring get prometheus kps-prometheus -o jsonpath='{.spec.retention}'; echo
kubectl -n monitoring get statefulset prometheus-kps-prometheus -o jsonpath='{.metadata.ownerReferences[0].kind}'; echo
```
