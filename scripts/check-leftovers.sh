#!/usr/bin/env bash
# =============================================================================
# check-leftovers.sh - lists things in ap-south-1 that cost money by the hour.
# Run after every destroy. Everything below should be EMPTY (except anything
# you intentionally kept, e.g. Project 1). Run:  bash scripts/check-leftovers.sh
# =============================================================================
set -uo pipefail
REGION="${AWS_REGION:-ap-south-1}"

echo "== EKS clusters (should be empty) =="
aws eks list-clusters --region "$REGION" --query 'clusters' --output text

echo "== Load balancers (ALB/NLB/CLB) =="
aws elbv2 describe-load-balancers --region "$REGION" \
  --query 'LoadBalancers[].[LoadBalancerName,Type,State.Code]' --output table
aws elb describe-load-balancers --region "$REGION" \
  --query 'LoadBalancerDescriptions[].LoadBalancerName' --output text

echo "== NAT gateways still available/pending =="
aws ec2 describe-nat-gateways --region "$REGION" \
  --filter Name=state,Values=available,pending \
  --query 'NatGateways[].[NatGatewayId,VpcId]' --output table

echo "== Elastic IPs (each costs money even if unused) =="
aws ec2 describe-addresses --region "$REGION" \
  --query 'Addresses[].[PublicIp,AllocationId,AssociationId]' --output table

echo "== Running/pending EC2 instances =="
aws ec2 describe-instances --region "$REGION" \
  --filters Name=instance-state-name,Values=running,pending \
  --query 'Reservations[].Instances[].[InstanceId,InstanceType,Tags[?Key==`Name`]|[0].Value]' \
  --output table

echo "== Unattached EBS volumes =="
aws ec2 describe-volumes --region "$REGION" --filters Name=status,Values=available \
  --query 'Volumes[].[VolumeId,Size]' --output table
