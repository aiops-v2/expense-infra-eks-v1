# Drill 8: Drain one node

**Break:** `kubectl drain` the node that does **not** run `mysql-0`.

**Expected:** the PDBs (`minAvailable: 1`) make the drain evict backend/frontend pods one
at a time, so the app keeps answering. `KubeNodeNotReady` is **not** expected: a drained
node is cordoned (`SchedulingDisabled`) but still Ready.

**Watch out (EBS is per AZ):** if Prometheus or Alertmanager ran on the drained node,
their pods stay **Pending** until you uncordon: their gp3 volume lives in that node's AZ
and the other node is in the other AZ. Check with `kubectl -n monitoring get pods -o wide`
and `kubectl describe pod` (`volume node affinity conflict`). That is why the script
never drains the MySQL node.

**Find the cause:**

```bash
kubectl get nodes
kubectl get pdb -A
```
