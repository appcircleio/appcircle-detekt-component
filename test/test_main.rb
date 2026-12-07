# frozen_string_literal: true

# ─── Coverage (must start before loading main.rb) ─────────────────────────────
unless defined?(Coverage) && Coverage.running?
  require 'coverage'
  Coverage.start
end

# ─── Dependencies ─────────────────────────────────────────────────────────────
require 'rspec'
require 'rspec/core/formatters/base_formatter'
require 'stringio'

MAIN_RB      = File.expand_path('../main.rb', __dir__)
PROJECT_ROOT = File.dirname(MAIN_RB)

# Top-level step code is guarded by `if __FILE__ == $PROGRAM_NAME`,
# so requiring main.rb only defines the helper functions.
require MAIN_RB

# ─── Custom Formatter ─────────────────────────────────────────────────────────
class ReadableFormatter < RSpec::Core::Formatters::BaseFormatter
  RSpec::Core::Formatters.register(
    self,
    :example_group_started,
    :example_group_finished,
    :example_passed,
    :example_failed,
    :example_pending,
    :dump_summary
  )

  PASS  = "\e[32;1m[ PASS ]\e[0m"
  FAIL  = "\e[31;1m[ FAIL ]\e[0m"
  ERROR = "\e[31;1m[ERROR ]\e[0m"
  SKIP  = "\e[33;1m[ SKIP ]\e[0m"

  DIVIDER     = "\e[90m#{'─' * 72}\e[0m"
  DIVIDER_FAT = "\e[90m#{'═' * 72}\e[0m"

  def initialize(output)
    super
    @depth    = 0
    @failures = []
    @counts   = { passed: 0, failed: 0, pending: 0 }
  end

  # Top-level describe groups cycle through distinct colors
  GROUP_COLORS = [
    "\e[34;1m",  # bold blue
    "\e[35;1m",  # bold magenta
    "\e[36;1m",  # bold cyan
    "\e[33;1m",  # bold yellow
  ].freeze

  def example_group_started(notification)
    group = notification.group
    if group.parent_groups.size <= 1
      output.puts if @depth.zero?
      color = GROUP_COLORS[@depth % GROUP_COLORS.size]
      output.puts "  #{color}#{group.description}\e[0m"
    else
      output.puts "    #{'  ' * (@depth - 1)}\e[90m▸ \e[0m\e[37m#{group.description}\e[0m"
    end
    @depth += 1
  end

  def example_group_finished(_notification)
    @depth -= 1 if @depth > 0
  end

  def example_passed(notification)
    @counts[:passed] += 1
    print_example(PASS, notification.example)
  end

  def example_failed(notification)
    @counts[:failed] += 1
    ex    = notification.example
    exc   = ex.execution_result.exception
    badge = exc.is_a?(RSpec::Expectations::ExpectationNotMetError) ? FAIL : ERROR
    print_example(badge, ex)
    @failures << notification
  end

  def example_pending(notification)
    @counts[:pending] += 1
    ex = notification.example
    output.puts "    #{'  ' * [0, @depth - 1].max}#{SKIP}  #{ex.description}"
  end

  def dump_summary(notification)
    output.puts
    output.puts DIVIDER_FAT

    unless @failures.empty?
      output.puts "\n  \e[1;31mFailures:\e[0m\n"
      @failures.each_with_index do |n, i|
        ex  = n.example
        exc = ex.execution_result.exception
        output.puts "  \e[1m#{i + 1}) #{ex.full_description}\e[0m"
        exc.message.lines.first(6).each do |line|
          output.puts "     \e[31m#{line.rstrip}\e[0m"
        end
        output.puts "     \e[90m# #{ex.location}\e[0m"
        output.puts
      end
      output.puts DIVIDER
    end

    t   = notification.examples.size
    p   = @counts[:passed]
    f   = @counts[:failed]
    s   = @counts[:pending]
    sec = format('%.3fs', notification.duration)

    parts = ["\e[32m#{p} passed\e[0m"]
    parts << "\e[31m#{f} failed\e[0m"  if f > 0
    parts << "\e[33m#{s} pending\e[0m" if s > 0

    overall = f.zero? ? "\e[32;1m✔  All #{t} tests passed\e[0m" : "\e[31;1m✖  #{f} of #{t} tests failed\e[0m"
    output.puts "\n  #{overall}"
    output.puts "  #{parts.join('  |  ')}  \e[90m(#{sec})\e[0m"
    output.puts DIVIDER_FAT
  end

  private

  def print_example(badge, example)
    indent = '  ' * [0, @depth - 1].max
    time   = format('%.3fs', example.execution_result.run_time)
    output.puts "    #{indent}#{badge}  #{example.description}  \e[90m(#{time})\e[0m"
  end
end

# ─── Tests ────────────────────────────────────────────────────────────────────

RSpec.describe '#get_env_variable' do
  around do |example|
    old = ENV['_AC_DETEKT_TEST_VAR']
    example.run
    ENV['_AC_DETEKT_TEST_VAR'] = old
  end

  context 'happy path' do
    it 'returns the value when the key is set' do
      ENV['_AC_DETEKT_TEST_VAR'] = 'detekt'
      expect(get_env_variable('_AC_DETEKT_TEST_VAR')).to eq('detekt')
    end

    it 'returns values containing spaces and flags unchanged' do
      ENV['_AC_DETEKT_TEST_VAR'] = '--continue --stacktrace'
      expect(get_env_variable('_AC_DETEKT_TEST_VAR')).to eq('--continue --stacktrace')
    end
  end

  context 'empty / nil input' do
    it 'returns nil when the key is missing' do
      ENV.delete('_AC_DETEKT_TEST_VAR')
      expect(get_env_variable('_AC_DETEKT_TEST_VAR')).to be_nil
    end

    it 'returns nil when the value is an empty string' do
      ENV['_AC_DETEKT_TEST_VAR'] = ''
      expect(get_env_variable('_AC_DETEKT_TEST_VAR')).to be_nil
    end
  end

  context 'error branch' do
    it 'raises TypeError when the key is nil' do
      expect { get_env_variable(nil) }.to raise_error(TypeError)
    end

    it 'lets callers abort with SystemExit when the value is missing' do
      ENV.delete('_AC_DETEKT_TEST_VAR')
      allow($stderr).to receive(:write)
      expect { get_env_variable('_AC_DETEKT_TEST_VAR') || abort('Missing value.') }
        .to raise_error(SystemExit)
    end
  end
end

# ─────────────────────────────────────────────────────────────────────────────

RSpec.describe '#run_command' do
  let(:captured) { StringIO.new }

  around do |example|
    original = $stdout
    $stdout = captured
    example.run
  ensure
    $stdout = original
  end

  context 'composed command string (no toolchain execution)' do
    let(:command) { 'cd /tmp/project && chmod +x ./gradlew && ./gradlew detekt --continue' }

    before do
      # Stub the backtick shell-out so the gradle toolchain is never executed.
      allow(self).to receive(:`) do |cmd|
        @executed = cmd
        system('true')
        'stubbed output'
      end
    end

    it 'passes the command string to the shell unchanged' do
      run_command(command)
      expect(@executed).to eq(command)
    end

    it 'logs the command with the @@[command] prefix' do
      run_command(command)
      expect(captured.string).to include("@@[command] #{command}")
    end

    it 'prints the command output' do
      run_command(command)
      expect(captured.string).to include('stubbed output')
    end
  end

  context 'happy path' do
    it 'returns true when the command succeeds' do
      expect(run_command('true')).to be(true)
    end

    it 'echoes the command stdout' do
      run_command('echo hello-detekt')
      expect(captured.string).to include('hello-detekt')
    end
  end

  context 'error branch' do
    it 'returns false when the command exits non-zero' do
      expect(run_command('exit 3')).to be(false)
    end

    it 'lets the caller abort with SystemExit when the command fails' do
      allow($stderr).to receive(:write)
      expect { run_command('false') || abort('Detekt failed!') }.to raise_error(SystemExit)
    end
  end

  context 'empty / nil input' do
    it 'raises ArgumentError with context for a nil command' do
      expect { run_command(nil) }.to raise_error(ArgumentError, /command is nil or empty/)
    end

    it 'raises ArgumentError with context for an empty command' do
      expect { run_command('') }.to raise_error(ArgumentError, /command is nil or empty/)
    end

    it 'raises ArgumentError with context for a whitespace-only command' do
      expect { run_command('   ') }.to raise_error(ArgumentError, /command is nil or empty/)
    end

    it 'does not log or execute anything for an empty command' do
      expect { run_command('') }.to raise_error(ArgumentError)
      expect(captured.string).to be_empty
    end
  end
end

# ─── Coverage Report ──────────────────────────────────────────────────────────
def print_coverage_report
  return unless defined?(Coverage) && Coverage.running?

  result = begin
    Coverage.result(stop: false, clear: false)
  rescue ArgumentError
    Coverage.result
  end

  main_path = result.keys.find { |p| p&.end_with?('main.rb') }
  return puts("\nCoverage: main.rb not found in results") unless main_path

  data      = result[main_path]
  lines     = data.each_with_index.reject { |c, _| c.nil? }
  total     = lines.size
  covered   = lines.count { |c, _| c.to_i > 0 }
  pct       = total.positive? ? (covered * 100.0 / total).round(1) : 100.0
  uncovered = lines.select { |c, _| c.to_i == 0 }.map { |_, i| i + 1 }

  color = pct == 100 ? "\e[32;1m" : pct >= 80 ? "\e[33m" : "\e[31m"
  bar_filled = (pct / 5).round
  bar = "\e[32m" + '█' * bar_filled + "\e[90m" + '░' * (20 - bar_filled) + "\e[0m"

  puts "\n\e[90m#{'═' * 72}\e[0m"
  puts '  Coverage Report'
  puts "\e[90m#{'─' * 72}\e[0m"
  puts "  main.rb  #{bar}  #{color}#{pct}%\e[0m  (#{covered}/#{total} lines)"
  if uncovered.any? && uncovered.size <= 20
    puts "  Uncovered lines: \e[90m#{uncovered.join(', ')}\e[0m"
  elsif uncovered.any?
    puts "  Uncovered lines: \e[90m#{uncovered.first(15).join(', ')} … (+#{uncovered.size - 15} more)\e[0m"
  end
  puts "\e[90m#{'═' * 72}\e[0m"
end

# ─── Runner ───────────────────────────────────────────────────────────────────
if __FILE__ == $PROGRAM_NAME
  RSpec.configure do |config|
    config.add_formatter ReadableFormatter
    config.color        = true
    config.order        = :defined
  end

  exit_code = RSpec::Core::Runner.run(['--order', 'defined'])
  print_coverage_report
  exit exit_code
end
