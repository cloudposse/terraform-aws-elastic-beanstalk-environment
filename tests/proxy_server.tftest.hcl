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

run "default_omits_proxy_server" {
  command = plan

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:elasticbeanstalk:environment:proxy"
    ]) == 0
    error_message = "ProxyServer should not be emitted when proxy_server is null"
  }
}

run "proxy_server_nginx" {
  command = plan

  variables {
    proxy_server = "nginx"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:environment:proxy" && s.name == "ProxyServer"
    ]) == "nginx"
    error_message = "ProxyServer should be nginx"
  }
}

run "proxy_server_none" {
  command = plan

  variables {
    proxy_server = "none"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:environment:proxy" && s.name == "ProxyServer"
    ]) == "none"
    error_message = "ProxyServer should be none"
  }
}

run "reject_invalid_proxy_server" {
  command = plan

  variables {
    proxy_server = "caddy"
  }

  expect_failures = [var.proxy_server]
}
