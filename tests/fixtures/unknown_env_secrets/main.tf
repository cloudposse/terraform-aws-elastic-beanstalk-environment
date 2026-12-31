resource "aws_secretsmanager_secret" "computed" {
  name = "computed-test-secret"
}

module "elastic_beanstalk_environment" {
  source = "../../.."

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

  env_secrets = {
    COMPUTED_SECRET = "${aws_secretsmanager_secret.computed.arn}:password"
    KNOWN_PARAM     = "arn:aws:ssm:us-east-2:111122223333:parameter/prod/api-key"
  }
}
