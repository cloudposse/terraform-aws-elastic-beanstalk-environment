mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/test" }
  }
  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111111111111:instance-profile/test" }
  }
  mock_resource "aws_security_group" {
    defaults = { arn = "arn:aws:ec2:us-east-2:111111111111:security-group/sg-12345678", id = "sg-12345678" }
  }
  mock_resource "aws_elastic_beanstalk_environment" {
    defaults = { load_balancers = ["arn:aws:elasticloadbalancing:us-east-2:111111111111:loadbalancer/app/awseb-test/abc"] }
  }
}

mock_provider "random" {}

variables {
  enabled                            = true
  namespace                          = "eg"
  name                               = "test"
  region                             = "us-east-2"
  elastic_beanstalk_application_name = "app"
  vpc_id                             = "vpc-12345678"
  application_subnets                = ["subnet-12345678"]
  solution_stack_name                = "64bit Amazon Linux 2023 v4.13.10 running Python 3.14"
  loadbalancer_type                  = "application"
  enable_loadbalancer_logs           = false
}

run "single_legacy_certificate_arn" {
  command = plan

  variables {
    loadbalancer_certificate_arn = "arn:aws:acm:us-east-2:111122223333:certificate/11111111-1111-1111-1111-111111111111"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elbv2:listener:443" && s.name == "SSLCertificateArns"
    ]) == "arn:aws:acm:us-east-2:111122223333:certificate/11111111-1111-1111-1111-111111111111"
    error_message = "Single loadbalancer_certificate_arn should remain backwards-compatible"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elbv2:listener:443" && s.name == "ListenerEnabled"
    ]) == "true"
    error_message = "HTTPS listener should be enabled"
  }
}

run "multiple_alb_certificate_arns" {
  command = plan

  variables {
    loadbalancer_certificate_arn = "arn:aws:acm:us-east-2:111122223333:certificate/00000000-0000-0000-0000-000000000000"
    loadbalancer_certificate_arns = [
      "arn:aws:acm:us-east-2:111122223333:certificate/11111111-1111-1111-1111-111111111111",
      "arn:aws:acm:us-east-2:111122223333:certificate/22222222-2222-2222-2222-222222222222",
      "arn:aws:acm:us-east-2:111122223333:certificate/11111111-1111-1111-1111-111111111111",
    ]
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elbv2:listener:443" && s.name == "SSLCertificateArns"
    ]) == "arn:aws:acm:us-east-2:111122223333:certificate/11111111-1111-1111-1111-111111111111,arn:aws:acm:us-east-2:111122223333:certificate/22222222-2222-2222-2222-222222222222"
    error_message = "loadbalancer_certificate_arns should take precedence, preserve order, and deduplicate"
  }
}

run "single_cert_in_list_with_classic_lb" {
  command = plan

  variables {
    loadbalancer_type = "classic"
    loadbalancer_certificate_arns = [
      "arn:aws:acm:us-east-2:111122223333:certificate/11111111-1111-1111-1111-111111111111",
    ]
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elb:listener:443" && s.name == "SSLCertificateId"
    ]) == "arn:aws:acm:us-east-2:111122223333:certificate/11111111-1111-1111-1111-111111111111"
    error_message = "Single certificate in loadbalancer_certificate_arns should work with classic LB"
  }
}

run "reject_multiple_certs_on_classic_lb" {
  command = plan

  variables {
    loadbalancer_type = "classic"
    loadbalancer_certificate_arns = [
      "arn:aws:acm:us-east-2:111122223333:certificate/11111111-1111-1111-1111-111111111111",
      "arn:aws:acm:us-east-2:111122223333:certificate/22222222-2222-2222-2222-222222222222",
    ]
  }

  expect_failures = [aws_elastic_beanstalk_environment.default]
}

run "iam_server_certificate_arn" {
  command = plan

  variables {
    loadbalancer_certificate_arns = [
      "arn:aws:iam::111122223333:server-certificate/my-server-cert",
    ]
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elbv2:listener:443" && s.name == "SSLCertificateArns"
    ]) == "arn:aws:iam::111122223333:server-certificate/my-server-cert"
    error_message = "IAM server certificate ARNs should be accepted"
  }
}

run "reject_invalid_certificate_arn" {
  command = plan

  variables {
    loadbalancer_certificate_arns = [
      "not-a-cert-arn",
    ]
  }

  expect_failures = [var.loadbalancer_certificate_arns]
}
