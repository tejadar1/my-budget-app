#!/usr/bin/env bash
# Prints which files read each shared money calculation (see docs/IMPACT.md).
cd "$(dirname "$0")/../native/Upside" || exit 1
for f in monthPlan billLines averageSpent recurringCharges spent totalSpent limit plannedLimit \
         committedSpending monthCheckIn savedAndInvested extraCardPayoff paybackDue stoppedShare; do
  files=$(grep -rlE "\b$f\(" --include=*.swift . | sed 's|.*/||; s|\.swift||' | sort -u | tr '\n' ' ')
  echo "$f: $files"
done
