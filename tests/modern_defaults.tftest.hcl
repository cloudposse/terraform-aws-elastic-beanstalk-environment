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
  enable_loadbalancer_logs           = false
}

run "modern_defaults" {
  command = plan

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:environment" && s.name == "LoadBalancerType"
    ]) == "application"
    error_message = "loadbalancer_type should default to application"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:ec2:instances" && s.name == "InstanceTypes"
    ]) == "t3.micro"
    error_message = "instance_type should default to t3.micro"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:autoscaling:launchconfiguration" && s.name == "RootVolumeType"
    ]) == "gp3"
    error_message = "root_volume_type should default to gp3"
  }

  assert {
    condition     = aws_iam_role_policy_attachment.service[0].policy_arn == "arn:aws:iam::aws:policy/AWSElasticBeanstalkManagedUpdatesCustomerRolePolicy"
    error_message = "prefer_legacy_service_policy should default to false and attach AWSElasticBeanstalkManagedUpdatesCustomerRolePolicy"
  }
}

run "legacy_overrides_remain_supported" {
  command = plan

  variables {
    loadbalancer_type            = "classic"
    instance_type                = "t2.micro"
    root_volume_type             = "gp2"
    prefer_legacy_service_policy = true
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:environment" && s.name == "LoadBalancerType"
    ]) == "classic"
    error_message = "Explicit loadbalancer_type = classic override should still work"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:ec2:instances" && s.name == "InstanceTypes"
    ]) == "t2.micro"
    error_message = "Explicit instance_type = t2.micro override should still work"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:autoscaling:launchconfiguration" && s.name == "RootVolumeType"
    ]) == "gp2"
    error_message = "Explicit root_volume_type = gp2 override should still work"
  }

  assert {
    condition     = aws_iam_role_policy_attachment.service[0].policy_arn == "arn:aws:iam::aws:policy/service-role/AWSElasticBeanstalkService"
    error_message = "Explicit prefer_legacy_service_policy = true override should still attach AWSElasticBeanstalkService"
  }
}
