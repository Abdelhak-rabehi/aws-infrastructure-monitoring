# ==========================================
# Application Load Balancer
# ==========================================

resource "aws_lb" "web" {
  name_prefix        = "web-"
  internal           = false
  load_balancer_type = "application"

  security_groups = [
    aws_security_group.alb.id
  ]

  subnets = [
    aws_subnet.public_a.id,
    aws_subnet.public_b.id
  ]

  tags = {
    Name = "${var.project_name}-alb"
  }

  depends_on = [
    aws_route_table_association.public
  ]
}

# ==========================================
# Target Group
# ==========================================

resource "aws_lb_target_group" "web" {
  name_prefix = "nginx-"

  vpc_id      = aws_vpc.main.id
  target_type = "instance"
  protocol    = "HTTP"
  port        = 80

  health_check {
    protocol            = "HTTP"
    path                = "/"
    port                = "traffic-port"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = {
    Name = "${var.project_name}-tg-web"
  }
}

# ==========================================
# Enregistrement des serveurs Web
# ==========================================

resource "aws_lb_target_group_attachment" "web" {

  for_each = {
    for key, server in local.servers : key => server
    if server.role == "web"
  }

  target_group_arn = aws_lb_target_group.web.arn

  target_id = aws_instance.servers[each.key].id

  port = 80
}

# ==========================================
# Listener HTTP
# ==========================================

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.web.arn

  port     = 80
  protocol = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }
}