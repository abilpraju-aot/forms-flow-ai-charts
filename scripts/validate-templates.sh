#!/bin/bash
# Template Validation Script for Forms Flow AI Helm Charts
# This script validates Helm templates and checks for common issues

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Script directory
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
CHARTS_DIR="$SCRIPT_DIR/../charts"

echo "================================================"
echo "Forms Flow AI Helm Chart Validation"
echo "================================================"
echo ""

# Function to print colored output
print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

# Track validation status
VALIDATION_PASSED=true

# Function to validate a chart
validate_chart() {
    local chart_path=$1
    local chart_name=$(basename $chart_path)
    
    echo "Validating chart: $chart_name"
    echo "----------------------------------------"
    
    # Check if Chart.yaml exists
    if [ ! -f "$chart_path/Chart.yaml" ]; then
        print_error "Chart.yaml not found in $chart_path"
        VALIDATION_PASSED=false
        return 1
    fi
    print_success "Chart.yaml exists"
    
    # Check if values.yaml exists
    if [ ! -f "$chart_path/values.yaml" ]; then
        print_error "values.yaml not found in $chart_path"
        VALIDATION_PASSED=false
        return 1
    fi
    print_success "values.yaml exists"
    
    # Check if templates directory exists
    if [ ! -d "$chart_path/templates" ]; then
        print_error "templates directory not found in $chart_path"
        VALIDATION_PASSED=false
        return 1
    fi
    print_success "templates directory exists"
    
    # Lint the chart
    echo ""
    echo "Running helm lint..."
    if helm lint "$chart_path" --strict; then
        print_success "Helm lint passed"
    else
        print_error "Helm lint failed"
        VALIDATION_PASSED=false
        return 1
    fi
    
    # Template the chart (dry-run)
    echo ""
    echo "Rendering templates (dry-run)..."
    if helm template test "$chart_path" --debug > /dev/null 2>&1; then
        print_success "Template rendering passed"
    else
        print_error "Template rendering failed"
        VALIDATION_PASSED=false
        return 1
    fi
    
    echo ""
}

# Function to validate with example values
validate_with_examples() {
    local chart_path=$1
    local chart_name=$(basename $chart_path)
    local example_file=$2
    local example_name=$(basename $example_file)
    
    echo "Validating $chart_name with $example_name"
    echo "----------------------------------------"
    
    if [ ! -f "$example_file" ]; then
        print_warning "Example file not found: $example_file"
        return 0
    fi
    
    # Template with example values
    if helm template test "$chart_path" -f "$example_file" --debug > /dev/null 2>&1; then
        print_success "Template rendering with $example_name passed"
    else
        print_error "Template rendering with $example_name failed"
        VALIDATION_PASSED=false
        return 1
    fi
    
    echo ""
}

# Check if helm is installed
if ! command -v helm &> /dev/null; then
    print_error "Helm is not installed. Please install Helm 3.8+ first."
    exit 1
fi

# Check Helm version
HELM_VERSION=$(helm version --short | cut -d'v' -f2 | cut -d'.' -f1)
if [ "$HELM_VERSION" -lt 3 ]; then
    print_error "Helm version 3.8+ is required"
    exit 1
fi
print_success "Helm version check passed"
echo ""

# Validate forms-flow-ai chart
if [ -d "$CHARTS_DIR/forms-flow-ai" ]; then
    validate_chart "$CHARTS_DIR/forms-flow-ai"
    
    # Validate with example values
    if [ -f "$CHARTS_DIR/examples/values-single-instance.yaml" ]; then
        validate_with_examples "$CHARTS_DIR/forms-flow-ai" "$CHARTS_DIR/examples/values-single-instance.yaml"
    fi
    
    if [ -f "$CHARTS_DIR/examples/values-ha-with-ssl.yaml" ]; then
        validate_with_examples "$CHARTS_DIR/forms-flow-ai" "$CHARTS_DIR/examples/values-ha-with-ssl.yaml"
    fi
else
    print_warning "forms-flow-ai chart not found"
fi

# Validate forms-flow-idm chart
if [ -d "$CHARTS_DIR/forms-flow-idm" ]; then
    validate_chart "$CHARTS_DIR/forms-flow-idm"
    
    # Validate with example values
    if [ -f "$CHARTS_DIR/examples/values-single-instance.yaml" ]; then
        validate_with_examples "$CHARTS_DIR/forms-flow-idm" "$CHARTS_DIR/examples/values-single-instance.yaml"
    fi
    
    if [ -f "$CHARTS_DIR/examples/values-ha-with-ssl.yaml" ]; then
        validate_with_examples "$CHARTS_DIR/forms-flow-idm" "$CHARTS_DIR/examples/values-ha-with-ssl.yaml"
    fi
else
    print_warning "forms-flow-idm chart not found"
fi

# Check for Bitnami dependencies
echo "Checking for Bitnami dependencies..."
echo "----------------------------------------"
if grep -r "bitnami" "$CHARTS_DIR/forms-flow-ai/Chart.yaml" 2>/dev/null; then
    print_error "Bitnami dependencies found in forms-flow-ai/Chart.yaml"
    VALIDATION_PASSED=false
else
    print_success "No Bitnami dependencies in forms-flow-ai/Chart.yaml"
fi

if grep -r "bitnami" "$CHARTS_DIR/forms-flow-idm/Chart.yaml" 2>/dev/null; then
    print_error "Bitnami dependencies found in forms-flow-idm/Chart.yaml"
    VALIDATION_PASSED=false
else
    print_success "No Bitnami dependencies in forms-flow-idm/Chart.yaml"
fi
echo ""

# Check for official images in values.yaml
echo "Checking for official images..."
echo "----------------------------------------"
if grep -q "repository: postgres" "$CHARTS_DIR/forms-flow-ai/values.yaml"; then
    print_success "Official PostgreSQL image found"
else
    print_error "Official PostgreSQL image not found"
    VALIDATION_PASSED=false
fi

if grep -q "repository: mongo" "$CHARTS_DIR/forms-flow-ai/values.yaml"; then
    print_success "Official MongoDB image found"
else
    print_error "Official MongoDB image not found"
    VALIDATION_PASSED=false
fi

if grep -q "repository: pgpool/pgpool" "$CHARTS_DIR/forms-flow-ai/values.yaml"; then
    print_success "Official Pgpool image found"
else
    print_error "Official Pgpool image not found"
    VALIDATION_PASSED=false
fi

if grep -q "repository: keycloak/keycloak" "$CHARTS_DIR/forms-flow-idm/values.yaml"; then
    print_success "Official Keycloak image found"
else
    print_error "Official Keycloak image not found"
    VALIDATION_PASSED=false
fi
echo ""

# Final summary
echo "================================================"
if [ "$VALIDATION_PASSED" = true ]; then
    print_success "All validations passed!"
    echo ""
    echo "Next steps:"
    echo "1. Test deployment: helm install test ./charts/forms-flow-ai -n test --create-namespace --dry-run"
    echo "2. Review rendered templates: helm template ./charts/forms-flow-ai > output.yaml"
    echo "3. Deploy to test environment"
    exit 0
else
    print_error "Some validations failed. Please review the errors above."
    exit 1
fi

