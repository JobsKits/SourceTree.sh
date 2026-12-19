# frozen_string_literal: true
# Created by Jobs on 2026年10月29日，星期四。
# 使用隔离用户目录和假动作脚本验证菜单寻址，不操作真实菜单或应用。

# JOBS_TERMINAL_STYLE_GUARD_V1_BEGIN
if $PROGRAM_NAME == __FILE__
  # 直接运行时由 fork 父进程保护配色；子进程继续原文件，不重放 Ruby 参数和预载模块。
  def jobs_terminal_style_bootstrap_v1
    return unless $PROGRAM_NAME == __FILE__
    plain = lambda do
      ENV.update('PLAIN_OUTPUT' => '1', 'NO_COLOR' => '1', 'FORCE_COLOR' => '0',
                 'CLICOLOR' => '0', 'ANSI_COLORS_DISABLED' => '1', 'npm_config_color' => 'false')
    end
    notify = lambda do |message|
      encoding = $stderr.external_encoding || Encoding::UTF_8
      $stderr.write((message + "\n").encode(encoding, invalid: :replace, undef: :replace))
    end
    return unless $stdin.tty? && $stdout.tty?
    return if ENV.key?('NO_COLOR') || ENV['PLAIN_OUTPUT'] == '1' ||
              ENV['IS_SOURCETREE_RUNTIME'] == '1' ||
              ENV.keys.any? { |key| key.match?(/\A(?:SOURCETREE|SOURCE_TREE)/i) }
    return if ['', 'dumb'].include?(ENV.fetch('TERM', ''))
    if File::ALT_SEPARATOR == '\\' || !Process.respond_to?(:fork) ||
       Thread.list.length > 1 || ENV['TMUX'] || ENV['STY']
      plain.call
      return
    end
    tty_name = IO.popen(['tty'], err: File::NULL, &:read).strip
    groups = IO.popen(['ps', '-o', 'pgid=', '-o', 'tpgid=', '-p', Process.pid.to_s], err: File::NULL, &:read).split
    unless tty_name.match?(%r{\A/dev/[A-Za-z0-9_./-]+\z}) && groups.length == 2 &&
           groups.all? { |group| group.match?(/\A\d+\z/) } && groups[0].to_i > 0 && groups[0] == groups[1]
      plain.call
      return
    end
    owner = ENV['JOBS_TERMINAL_STYLE_OWNER']
    if ENV['JOBS_TERMINAL_STYLE_TTY'] == tty_name && owner && owner.match?(/\A\d+\z/)
      begin
        Process.kill(0, owner.to_i)
        return
      rescue Errno::ESRCH, Errno::EPERM
      end
    end
    require 'io/console'
    require 'tmpdir'
    if Thread.list.length > 1
      plain.call
      return
    end
    tty = File.open('/dev/tty', 'r+')
    tty.binmode
    tty.sync = true
    keys = ['10', '11', '12'] + (0..15).map { |index| "4;#{index}" }
    palette = %w[000000 ff5f56 5fd787 ffd75f 5fafff d787ff 5fd7ff eeeeee
                 9e9e9e ff8787 87ffaf ffff87 87bfff ffafff afffff ffffff]
    targets = { '10' => 'ffffff', '11' => '000000', '12' => 'ffffff' }
    palette.each_with_index { |color, index| targets["4;#{index}"] = color }
    query = lambda do |key|
      tty.write("\e]#{key};?\a")
      bytes = ''.b
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 0.3
      loop do
        remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
        return nil if remaining <= 0 || !IO.select([tty], nil, nil, remaining)
        piece = tty.read_nonblock(256, exception: false)
        next if piece == :wait_readable
        return nil unless piece && !piece.empty?
        bytes << piece
        return nil if bytes.bytesize > 256 || !bytes.start_with?("\e".b)
        break if bytes.end_with?("\a".b) || bytes.end_with?("\e\\".b)
      end
      match = bytes.match(/\A\e\]#{Regexp.escape(key)};rgb:([0-9a-fA-F]{1,4})\/([0-9a-fA-F]{1,4})\/([0-9a-fA-F]{1,4})(?:\a|\e\\)\z/n)
      return nil unless match
      components = match.captures.map { |hex| (hex.to_i(16) * 65535.0 / (16**hex.length - 1)).round }
      { raw: bytes, rgb: components }
    rescue IOError, SystemCallError
      nil
    end
    snapshot = lambda do
      values = {}
      tty.raw(min: 0, time: 0, intr: true) do
        keys.each do |key|
          value = query.call(key)
          return nil unless value
          values[key] = value
        end
      end
      values
    rescue IOError, SystemCallError, ArgumentError
      nil
    end
    original = snapshot.call
    unless original
      notify.call('终端不支持完整配色保存，或启动时收到其它输入；保留原配色并使用纯文本。')
      tty.close
      plain.call
      return
    end
    directory = Dir.mktmpdir('jobs-terminal-style-')
    recovery = File.join(directory, 'restore.sh')
    original_bytes = keys.map { |key| original.fetch(key).fetch(:raw) }.join
    recovery_source = "#!/bin/sh\n" \
      "[ -t 0 ] && [ \"$(tty)\" = '#{tty_name}' ] || { printf '请在原终端运行恢复入口。\\n' >&2; exit 1; }\n" \
      "printf '本操作会覆盖此终端当前配色。确认恢复脚本启动前的配色，请输入 YES：' >&2\n" \
      "IFS= read -r jobs_restore_choice\n[ \"$jobs_restore_choice\" = YES ] || exit 1\n" \
      "printf '%s\\033[0m' '#{original_bytes}' > /dev/tty\n"
    File.open(recovery, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
      file.binmode
      file.write(recovery_source.b)
    end
    notify.call("本次终端临时使用黑底白字；强退后恢复入口：sh \"#{recovery}\"")
    changed = false
    applied = nil
    # 比较仍生效的本轮颜色，只恢复未被用户另行修改的项。
    cleanup = lambda do
      current = applied && snapshot.call
      unless current
        notify.call("终端配色未能安全自动恢复；确认覆盖当前配色后可运行：sh \"#{recovery}\"")
        return false
      end
      conflicts = []
      restore_bytes = ''.b
      keys.each do |key|
        if current.fetch(key).fetch(:rgb) == applied.fetch(key).fetch(:rgb)
          restore_bytes << original.fetch(key).fetch(:raw)
        else
          conflicts << key
        end
      end
      tty.write(restore_bytes + "\e[0m".b)
      if conflicts.empty?
        File.unlink(recovery)
        Dir.rmdir(directory)
        true
      else
        notify.call("检测到运行期间的配色变更，已保留这些项：#{conflicts.join(' ')}")
        notify.call("确认要覆盖后续改色时才使用恢复入口：sh \"#{recovery}\"")
        false
      end
    rescue IOError, SystemCallError
      notify.call("终端配色未能安全自动恢复；确认覆盖当前配色后可运行：sh \"#{recovery}\"")
      false
    end
    child_pid = nil
    guardian = false
    interrupted = nil
    previous_signals = {}
    %w[INT TERM HUP].each do |name|
      previous_signals[name] = Signal.trap(name) do
        interrupted = name
        if child_pid && name != 'INT'
          begin
            Process.kill(name, child_pid)
          rescue Errno::ESRCH
          end
        end
      end
    end
    begin
      changed = true
      tty.write(targets.map { |key, color| "\e]#{key};##{color}\a" }.join + "\e[0m")
      applied = snapshot.call
      unless applied
        notify.call('无法核实本次临时配色，已停止启动业务。')
        raise SystemExit, 1
      end
      desired = targets.all? do |key, hex|
        rgb = hex.scan(/../).map { |component| component.to_i(16) * 257 }
        applied.fetch(key).fetch(:rgb).zip(rgb).all? { |actual, expected| (actual - expected).abs <= 255 }
      end
      unless desired
        notify.call('终端未接受本次配色，恢复后使用纯文本。')
        restored = cleanup.call
        changed = false
        raise SystemExit, 1 unless restored
        plain.call
        return
      end
      if interrupted
        raise SystemExit, 128 + Signal.list.fetch(interrupted)
      end
      if Thread.list.length > 1
        restored = cleanup.call
        changed = false
        raise SystemExit, 1 unless restored
        plain.call
        return
      end
      $stdout.flush
      $stderr.flush
      begin
        child_pid = Process.fork
      rescue NotImplementedError, SystemCallError
        restored = cleanup.call
        changed = false
        raise SystemExit, 1 unless restored
        plain.call
        return
      end
      unless child_pid
        changed = false
        ENV['JOBS_TERMINAL_STYLE_TTY'] = tty_name
        ENV['JOBS_TERMINAL_STYLE_OWNER'] = Process.ppid.to_s
        raise SystemExit, 128 + Signal.list.fetch(interrupted) if interrupted
        return
      end
      guardian = true
      result = nil
      loop do
        begin
          _, result = Process.wait2(child_pid)
          break
        rescue Interrupt, Errno::EINTR
        end
      end
      status_code = result.exitstatus || 128 + result.termsig
      %w[INT TERM HUP].each { |name| Signal.trap(name, 'IGNORE') }
      restored = cleanup.call
      changed = false
      status_code = 1 if !restored && status_code.zero?
      tty.close
      Process.exit!(status_code)
    ensure
      if changed
        %w[INT TERM HUP].each { |name| Signal.trap(name, 'IGNORE') }
        cleanup.call
      end
      previous_signals.each { |name, handler| Signal.trap(name, handler) } unless guardian
      tty.close unless tty.closed?
    end
  rescue IOError, SystemCallError, LoadError => error
    if guardian
      notify.call("终端保护监督进程异常：#{error.message}")
      Process.exit!(1)
    end
    raise SystemExit, 1 if changed
    notify.call("终端保护不可用，使用纯文本：#{error.message}")
    plain.call
  end
  jobs_terminal_style_bootstrap_v1

end
# JOBS_TERMINAL_STYLE_GUARD_V1_END

require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'open3'
require 'shellwords'
require 'tmpdir'
require 'uri'

class InstallerMenuCompatibilityTests < Minitest::Test
  PACKAGE = File.expand_path('../【MacOS】安装SourceTree自定义菜单.command', File.dirname(__dir__))
  SCRIPT = File.join(PACKAGE, '【MacOS】安装SourceTree自定义菜单.command')
  TEMPLATE = File.join(PACKAGE, 'actions.plist')
  FLUTTER_SCRIPT = '【MacOS@SourceTree】🐦打开：运行Flutter项目.command'
  FLUTTER_SETUP = '【MacOS@SourceTree】🚀一键配置Flutter项目.command'
  POD_TERMINAL_UPDATE = '【MacOS@SourceTree】🫘打开终端运行Pod Update.command'
  POD_SOURCETREE_UPDATE = '【MacOS@SourceTree】🫘在Sourcetree中运行Pod Update.command'
  POD_TITLES = {
    '【MacOS@SourceTree】🫘打开终端运行Pod Install.command' => '🫘Pod_Install@终端',
    '【MacOS@SourceTree】🫘在Sourcetree中运行Pod Install.command' => '🫘Pod_Install@Sourcetree',
    POD_TERMINAL_UPDATE => '🫘Pod_Update@终端',
    POD_SOURCETREE_UPDATE => '🫘Pod_Update@Sourcetree'
  }.freeze

  def setup
    @root = File.realpath(Dir.mktmpdir('st-menu-compat-', '/tmp'))
    @source = File.join(@root, '源用户 甲', "资料 ' $(touch NEVER)", 'JobsCommand@SourceTree')
    @deployed = File.join(@root, '目标用户 乙', 'SourceTree.command')
    @legacy = File.join(File.dirname(@deployed), 'JobsCommand@SourceTree')
    @library = File.join(@root, 'installer.zsh')
    @template = File.join(@root, 'template.plist')
    @current = File.join(@root, 'current.plist')
    File.write(@library, File.read(SCRIPT).sub(/^main "\$@"\s*\z/, ''))
    @items = read_archive(TEMPLATE)
    assert_equal 37, @items.length, '模板应只包含现行的 37 项仓库动作'
    @items.each do |item|
      name = File.basename(item.fetch('target'))
      item['target'] = File.join('/Users/模板用户/SourceTree.command/SourceTree@MacOS', name, name)
    end
    make_library(@source)
    make_library(@deployed)
    write_archive(@template, @items)
    write_archive(@current, rebase(@items, '/Users/另一台Mac用户/JobsCommand@SourceTree'))
  end

  def teardown
    FileUtils.remove_entry(@root) if @root && File.directory?(@root)
  end

  def jxa(program, *arguments)
    out, err, result = Open3.capture3('/usr/bin/osascript', '-l', 'JavaScript', '-', *arguments, stdin_data: program)
    assert result.success?, out + err
    out
  end

  def read_archive(path)
    JSON.parse(jxa(<<~'JXA', path))
      ObjC.import('Foundation');
      function run(argv) {
        var data = $.NSData.dataWithContentsOfFile(argv[0]);
        return JSON.stringify(ObjC.deepUnwrap($.NSKeyedUnarchiver.unarchiveObjectWithData(data)));
      }
    JXA
  end

  def write_archive(path, items)
    json = File.join(@root, 'archive-input.json')
    File.write(json, JSON.generate(items))
    jxa(<<~'JXA', json, path)
      ObjC.import('Foundation');
      function run(argv) {
        var json = ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null));
        var data = $.NSKeyedArchiver.archivedDataWithRootObject($(JSON.parse(json)));
        if (!data.writeToFileAtomically(argv[1], true)) throw new Error('Cannot write test archive');
        return 'fixture archive saved';
      }
    JXA
  end

  def copy_items(items = @items)
    JSON.parse(JSON.generate(items))
  end

  def rebase(items, root)
    copy_items(items).each do |item|
      name = File.basename(item.fetch('target'))
      item['target'] = action_path(root, name)
    end
  end

  def action_path(root, name)
    File.join(root, 'SourceTree@MacOS', name, name)
  end

  def make_library(root)
    @items.each do |item|
      path = action_path(root, File.basename(item.fetch('target')))
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "#!/bin/zsh\nexit 0\n")
      File.chmod(0o755, path)
    end
  end

  def run_fixture(body, source: @source, deployed: @deployed, output: 'merged.plist', input: '')
    result_file = File.join(@root, output)
    environment = {
      'HOME' => File.dirname(deployed), 'TMPDIR' => @root,
      'ST_SOURCE' => source, 'ST_DEPLOYED' => deployed, 'ST_LEGACY' => @legacy,
      'ST_TEMPLATE' => @template, 'ST_CURRENT' => @current,
      'ST_OUTPUT' => result_file,
      'ST_LOG' => File.join(@root, 'merge.log'), 'ST_TRACE' => File.join(@root, 'wrapper.trace')
    }
    body = <<~ZSH
      source #{@library.shellescape}
      SOURCE_PACKAGE_ROOT="$ST_SOURCE"
      LEGACY_HOME_PACKAGE_ROOT="$ST_LEGACY"
      BACKUP_PACKAGE_ROOT="$ST_SOURCE"
      DEPLOY_TARGET_PACKAGE="$ST_DEPLOYED"
      DEPLOYED_PACKAGE_ROOT="$ST_DEPLOYED"
      LOCAL_ACTIONS_PLIST="$ST_TEMPLATE"
      TARGET_ACTIONS_PLIST="$ST_CURRENT"
      PLAIN_OUTPUT=1
      RUNTIME_INITIALIZED=1
      LOG_FILE="$ST_LOG"
      : > "$LOG_FILE"
      #{body}
    ZSH
    out, err, result = Open3.capture3(environment, '/bin/zsh', '-f', '-c', body, stdin_data: input)
    [out, err, result, result_file]
  end

  def run_merge(**options)
    run_fixture('merge_actions_preserving_titles "$ST_OUTPUT"', **options)
  end

  def wrapper_stubs(pause_body)
    <<~ZSH
      pause_sourcetree_before_menu_sync() {
        print -r -- pause >> "$ST_TRACE"
        #{pause_body}
      }
      copy_file_with_backup() {
        print -r -- copy >> "$ST_TRACE"
        /bin/cp "$1" "$2"
      }
      sync_sourcetree_to_peer_packages() {
        print -r -- peers >> "$ST_TRACE"
      }
      restart_sourcetree_if_needed() {
        print -r -- "reopen:$SOURCETREE_NEEDS_REOPEN" >> "$ST_TRACE"
      }
      sync_current_actions_to_sourcetree
    ZSH
  end

  def assert_managed_root(items, root)
    expected = rebase(@items, root).map { |item| item.fetch('target') }
    assert_equal expected.sort, items.map { |item| item.fetch('target') }.sort
  end

  def test_release_destination_uses_the_runtime_basename_independently_of_the_source
    out, err, result, = run_fixture(<<~'ZSH', input: "\n")
      read() {
        print -r -- "$2"
        builtin read "$@"
      }
      ask_deploy_target_package
      print -r -- "$DEPLOY_TARGET_PACKAGE"
      build_deploy_target_package_path "$HOME/含 空格"
      build_deploy_target_package_path "~/SourceTree.command"
      build_deploy_target_package_path "~/custom/JobsCommand@SourceTree"
    ZSH
    assert result.success?, out + err
    assert_equal 1, out.scan("直接回车使用 #{@deployed}").length
    assert_equal [@deployed, File.join(File.dirname(@deployed), '含 空格', 'SourceTree.command'),
                  @deployed, File.join(File.dirname(@deployed), 'custom', 'JobsCommand@SourceTree')], out.lines.last(4).map(&:chomp)
  end

  def test_existing_runtime_prompts_once_and_requires_exact_uppercase_yes
    { "\n" => false, "yes\n" => false, " YES\n" => false, "YES \n" => false, "YES\n" => true }.each do |input, replaces|
      out, err, result, = run_fixture(<<~'ZSH', input: input)
        read() {
          print -r -- "$2"
          builtin read "$@"
        }
        if confirm_replace_existing_package; then
          print -r -- replace
        else
          print -r -- keep
        fi
      ZSH
      assert result.success?, out + err
      assert_equal 1, out.scan('直接回车保留现有库').length
      assert_equal 1, out.scan('全大写 YES').length
      assert_equal(replaces ? "replace\n" : "keep\n", out.lines.last)
    end
  end

  def test_two_user_homes_retarget_foreign_template_to_complete_deployed_library
    ['本机 用户', '另一台 访客'].each_with_index do |username, index|
      deployed = File.join(@root, 'Users', username, 'SourceTree.command')
      make_library(deployed)
      out, err, result, output = run_merge(deployed: deployed, output: "machine-#{index}.plist")
      assert result.success?, out + err
      assert_managed_root(read_archive(output), deployed)
      refute File.exist?(File.join(@root, 'NEVER'))
    end
  end

  def test_incomplete_deployed_library_rejects_without_falling_back_to_healthy_backup
    name = File.basename(@items.last.fetch('target'))
    missing = action_path(@deployed, name)
    FileUtils.rm(missing)
    assert File.executable?(action_path(@source, name))
    before = File.binread(@current)
    out, err, result, output = run_merge
    refute result.success?, out + err
    refute File.exist?(output)
    assert_includes out + err, '运行库校验失败'
    assert_includes out + err, missing
    assert_equal before, File.binread(@current)
  end

  def test_backup_library_cannot_be_selected_as_a_deployment_or_menu_target
    ['ensure_deploy_target_is_safe', 'merge_actions_preserving_titles "$ST_OUTPUT"'].each do |body|
      out, err, result, output = run_fixture(body, deployed: @source)
      refute result.success?, out + err
      assert_includes out + err, '备份'
      refute File.exist?(output)
    end
  end

  def test_runtime_entry_symlink_into_backup_is_rejected
    name = File.basename(@items.first.fetch('target'))
    entry = action_path(@deployed, name)
    FileUtils.rm(entry)
    File.symlink(action_path(@source, name), entry)
    out, err, result, output = run_merge
    refute result.success?, out + err
    assert_includes out + err, '脚本指向备份目录'
    refute File.exist?(output)
  end

  def test_actions_already_bound_to_backup_retarget_with_existing_fields
    current = rebase(@items, @source)
    current.first['name'] = '🔧自定义标题'
    custom_name = '日常工具.command'
    backup_script = File.join(@source, '用户工具', custom_name)
    deployed_script = File.join(@deployed, '用户工具', custom_name)
    [backup_script, deployed_script].each do |file|
      FileUtils.mkdir_p(File.dirname(file))
      File.write(file, "#!/bin/zsh\nexit 0\n")
      File.chmod(0o755, file)
    end
    custom_action = current.first.merge('target' => backup_script, 'name' => '🔧日常工具', 'shortcutKeyCode' => 19)
    write_archive(@current, current + [custom_action])
    out, err, result, output = run_merge
    assert result.success?, out + err
    items = read_archive(output)
    migrated = items.find { |item| File.basename(item.fetch('target')) == File.basename(current.first.fetch('target')) }
    assert_equal current.first.merge('target' => action_path(@deployed, File.basename(current.first.fetch('target')))), migrated
    assert_equal custom_action.merge('target' => deployed_script), items.last
    assert items.none? { |item| item.fetch('target').start_with?(@source + '/') }

    FileUtils.rm(deployed_script)
    out, err, result, output = run_merge(output: 'missing-extra.plist')
    refute result.success?, out + err
    assert_includes out + err, '自定义动作无法关联运行库'
    refute File.exist?(output)
  end

  def test_extra_action_from_legacy_runtime_keeps_its_relative_path_and_fields
    current = rebase(@items, @legacy)
    extra_path = File.join('custom tools', 'tool.command')
    entry = File.join(@deployed, extra_path)
    FileUtils.mkdir_p(File.dirname(entry))
    File.write(entry, "#!/bin/zsh\nexit 0\n")
    File.chmod(0o755, entry)
    custom = current.first.merge('target' => File.join(@legacy, extra_path), 'name' => '🔧本机动作')
    write_archive(@current, current + [custom])

    out, err, result, output = run_merge
    assert result.success?, out + err
    items = read_archive(output)
    assert_managed_root(items[0...-1], @deployed)
    assert_equal custom.merge('target' => entry), items.last
  end

  def test_unrelated_custom_action_under_a_same_named_folder_keeps_its_target
    current = rebase(@items, @deployed)
    basename = File.basename(current.first.fetch('target'))
    external = File.join(@root, 'extra', 'SourceTree.command', basename)
    custom = current.first.merge('target' => external, 'name' => '🔧独立动作')
    write_archive(@current, current + [custom])

    out, err, result, output = run_merge
    assert result.success?, out + err
    assert_equal custom, read_archive(output).last
  end

  def test_directories_and_nonexecutable_files_are_rejected_as_action_scripts
    name = File.basename(@items.first.fetch('target'))
    path = action_path(@deployed, name)
    FileUtils.rm(path)
    FileUtils.mkdir_p(path)
    out, err, result, output = run_merge(output: 'directory.plist')
    refute result.success?, out + err
    refute File.exist?(output)
    assert_includes out + err, '不是普通脚本文件'

    FileUtils.rmdir(path)
    File.write(path, "#!/bin/zsh\nexit 0\n")
    File.chmod(0o644, path)
    out, err, result, output = run_merge(output: 'nonexecutable.plist')
    refute result.success?, out + err
    refute File.exist?(output)
    assert_includes out + err, '脚本不可执行'
  end

  def test_legacy_ascii_colon_flutter_path_migrates_to_the_fullwidth_path
    legacy_template = copy_items
    legacy_current = rebase(@items, '/Users/旧Mac用户/JobsCommand@SourceTree')
    [legacy_template, legacy_current].each do |items|
      flutter = items.find { |item| File.basename(item.fetch('target')) == FLUTTER_SCRIPT }
      refute_nil flutter
      flutter['target'] = flutter.fetch('target').gsub('打开：运行Flutter项目', '打开:运行Flutter项目')
    end
    write_archive(@template, legacy_template)
    write_archive(@current, legacy_current)
    out, err, result, output = run_merge
    assert result.success?, out + err
    items = read_archive(output)
    assert_equal @items.length, items.length
    assert_equal 1, items.count { |item| item.fetch('target') == action_path(@deployed, FLUTTER_SCRIPT) }
    refute items.any? { |item| item.fetch('target').include?('打开:运行Flutter项目') }
  end

  def test_flutter_setup_precedes_run_and_is_restored_from_old_archives
    old = @items.reject { |item| File.basename(item.fetch('target')) == FLUTTER_SETUP }
    assert_equal 36, old.size
    write_archive(@template, old)
    write_archive(@current, old)
    out, err, result, output = run_merge
    assert result.success?, out + err
    items = read_archive(output)
    assert_equal rebase(@items, @deployed), items
    index = items.index { |item| item['target'] == action_path(@deployed, FLUTTER_SETUP) }
    setup = items.fetch(index)
    assert_equal action_path(@deployed, FLUTTER_SCRIPT), items.fetch(index + 1)['target']
    assert_equal ['🚀 一键配置 Flutter 项目', '$REPO', true, false], setup.values_at('name', 'params', 'repoAction', 'fileAction')

    setup.merge!('name' => '🧰配置我的项目', 'shortcutKeyCode' => 31, 'separateWindow' => true)
    write_archive(@current, items)
    out, err, result, output = run_merge
    assert result.success?, out + err
    assert_equal items, read_archive(output)
  end

  def test_flutter_setup_dispatches_only_the_selected_root_without_executing_it
    # 用本地替身记录发往宿主的参数，不打开用户的配置窗口。
    entry = File.join(File.dirname(PACKAGE), FLUTTER_SETUP, FLUTTER_SETUP)
    app = File.join(@root, '安装目录 甲', 'JobsFlutterTools.app')
    tools = File.join(app, 'Contents/Resources/Tools')
    FileUtils.mkdir_p(tools)
    FileUtils.mkdir_p(File.join(app, 'Contents/MacOS'))
    executable = File.join(app, 'Contents/MacOS/JobsFlutterTools')
    FileUtils.touch([executable, File.join(tools, 'OpenSetupWindow.zsh'), File.join(tools, 'SetupFlutterProject.zsh')])
    File.chmod(0o755, executable)
    script = File.join(@root, '改名后 入口.command')
    source = File.read(entry).sub(%r{^setup_host\(\) \{.*?^\}}m, 'setup_host() { print -r -- "$ST_HOST"; }')
    File.write(script, source.sub('/usr/bin/open -a', 'print -rl -- -a'))
    project = File.join(@root, "汉字 + % & # ' $(touch NEVER)")
    FileUtils.mkdir_p(project)
    manifest = File.join(project, 'pubspec.yaml')
    env = { 'SOURCETREE_TEST' => '1', 'ST_HOST' => app, 'HOME' => @root, 'LC_ALL' => 'C' }
    invoke = ->(*args) { Open3.capture3(env, '/bin/zsh', '-f', script, *args, chdir: @root) }
    [[], [project, 'wrong'], [project], ['.']].each { |args| refute invoke.call(*args).last.success? }
    ['', 'dev_dependencies: { flutter: { sdk: flutter } }', 'dependencies: { flutter: { path: x } }'].each do |text|
      File.write(manifest, text)
      refute invoke.call(project).last.success?
    end
    File.write(manifest, "dependencies:\n  flutter:\n    sdk: flutter\n")
    out, err, result = invoke.call(project)
    assert result.success?, out + err
    refute_includes out, "\e"
    assert_equal ['-a', app, '-u'], out.lines.first(3).map(&:chomp)
    url = URI.parse(out.lines.fetch(3).chomp)
    assert_equal ['jobsfluttertools', 'project-setup', ''], [url.scheme, url.host, url.path]
    assert_equal [['path', project]], URI.decode_www_form(url.query)
    refute File.exist?(File.join(@root, 'NEVER'))
    out, err, result = invoke.call(project, '--check')
    assert result.success?, out + err
    refute_includes out.lines.map(&:chomp), '-a'
    config = File.join(@root, 'Library/Application Support/JobsFinderExtensions/flutter-tools-features.conf')
    FileUtils.mkdir_p(File.dirname(config))
    File.write(config, 'run,pub-get')
    refute invoke.call(project).last.success?
    File.write(config, 'run,project-setup')
    assert invoke.call(project).last.success?
    FileUtils.rm(executable)
    refute invoke.call(project).last.success?
  end

  def assert_pod_action_group(items)
    expected_targets = POD_TITLES.keys.map { |script| action_path(@deployed, script) }
    pod_actions = items.select { |item| expected_targets.include?(item.fetch('target')) }
    assert_equal expected_targets, pod_actions.map { |item| item.fetch('target') }
    first_pod_index = items.index(pod_actions.first)
    assert_equal pod_actions, items.slice(first_pod_index, POD_TITLES.length)
    assert_equal POD_TITLES.values, pod_actions.map { |item| item.fetch('name') }
    pod_actions.each do |item|
      assert_equal '$REPO', item.fetch('params')
      assert_equal true, item.fetch('repoAction')
      assert_equal false, item.fetch('fileAction')
    end
    pod_actions
  end

  def test_old_archives_get_both_pod_update_actions_after_pod_install
    update_scripts = [POD_TERMINAL_UPDATE, POD_SOURCETREE_UPDATE]
    legacy_template = copy_items.reject { |item| update_scripts.include?(File.basename(item.fetch('target'))) }
    legacy_template.each do |item|
      name = File.basename(item.fetch('target'))
      item['target'] = File.join('/Users/旧Mac用户/SourceTree.command/MacOS', name, name)
    end
    write_archive(@template, legacy_template)
    write_archive(@current, legacy_template)

    out, err, result, output = run_merge
    assert result.success?, out + err
    items = read_archive(output)
    assert_managed_root(items, @deployed)
    pod_actions = assert_pod_action_group(items)
    update_scripts.each do |script|
      original = @items.find { |item| File.basename(item.fetch('target')) == script }
      actual = pod_actions.find { |item| item.fetch('target') == action_path(@deployed, script) }
      assert_equal original.merge('target' => action_path(@deployed, script)), actual
    end
    assert_equal [true, true, false, true], pod_actions.map { |item| item.fetch('separateWindow') }
    assert pod_actions.last.fetch('showFullOutput')
  end

  def test_reinstall_standardizes_existing_pod_titles_and_preserves_other_fields
    current = rebase(@items, '/Users/旧Mac用户/JobsCommand@SourceTree')
    current.reject! { |item| File.basename(item.fetch('target')) == POD_SOURCETREE_UPDATE }
    pod_items = current.select { |item| POD_TITLES.key?(File.basename(item.fetch('target'))) }
    pod_items.each { |item| item['name'] = '🔧旧 CocoaPods 标题' }
    terminal_update = pod_items.last
    terminal_update['name'] = '🫘打开终端运行Pod Update'
    write_archive(@template, current)
    terminal_update['separateWindow'] = true
    terminal_update['shortcutKeyCode'] = 19
    terminal_update['shortcutKeyDisplay'] = '⌘2'
    terminal_update['customSetting'] = '保留'
    write_archive(@current, current)

    out, err, result, output = run_merge
    assert result.success?, out + err
    items = read_archive(output)
    assert_managed_root(items, @deployed)
    pod_actions = assert_pod_action_group(items)
    expected = terminal_update.merge('target' => action_path(@deployed, POD_TERMINAL_UPDATE),
      'name' => POD_TITLES.fetch(POD_TERMINAL_UPDATE))
    assert_equal expected, pod_actions.find { |item| item.fetch('target') == expected.fetch('target') }

    write_archive(@current, items)
    out, err, result, second_output = run_merge(output: 'pod-reinstalled.plist')
    assert result.success?, out + err
    assert_equal items, read_archive(second_output)
  end

  def test_user_fields_and_extra_actions_survive_retargeting_and_reinstallation
    current = rebase(@items, '/Users/旧Mac用户/JobsCommand@SourceTree')
    customized = current.first
    customized['name'] = '🎯自取标题'
    customized['shortcutKeyCode'] = 19
    customized['shortcutKeyModifiers'] = 1_048_576
    customized['shortcutKeyDisplay'] = '⌘2'
    customized['separateWindow'] = !customized['separateWindow']
    customized['customSetting'] = { 'nested' => ['保持', 7, false] }
    extra = customized.merge('target' => File.join(@root, '自有 工具', 'custom.command'), 'name' => '🧪额外动作')
    current << extra
    write_archive(@current, current)
    out, err, result, output = run_merge
    assert result.success?, out + err
    items = read_archive(output)
    assert_equal @items.length + 1, items.length
    actual = items.find { |item| File.basename(item.fetch('target')) == File.basename(customized.fetch('target')) }
    expected = customized.merge('target' => action_path(@deployed, File.basename(customized.fetch('target'))))
    assert_equal expected, actual
    assert_equal extra, items.last

    write_archive(@current, items)
    out, err, result, second = run_merge(output: 'second.plist')
    assert result.success?, out + err
    assert_equal items, read_archive(second)
  end

  def test_sync_reports_the_runtime_once_whether_or_not_the_app_was_running
    [false, true].each do |running|
      trace = File.join(@root, 'wrapper.trace')
      FileUtils.rm_f(trace)
      write_archive(@current, rebase(@items, '/Users/另一台Mac用户/JobsCommand@SourceTree'))
      out, err, result, = run_fixture(wrapper_stubs("SOURCETREE_NEEDS_REOPEN=#{running ? 1 : 0}"))
      assert result.success?, out + err
      assert_equal 1, (out + err).scan('菜单运行库：').length
      assert_equal ['pause', 'copy', 'peers', "reopen:#{running ? 1 : 0}"], File.readlines(trace, chomp: true)
      assert_managed_root(read_archive(@current), @deployed)
      assert_empty Dir.glob(File.join(@root, 'sourcetree-actions.*'))
    end
  end

  def test_sync_preflight_failure_does_not_pause_or_overwrite
    FileUtils.rm(action_path(@deployed, File.basename(@items.first.fetch('target'))))
    before = File.binread(@current)
    out, err, result, = run_fixture(wrapper_stubs('SOURCETREE_NEEDS_REOPEN=1'))
    refute result.success?, out + err
    assert_includes out + err, '菜单预检失败'
    refute File.exist?(File.join(@root, 'wrapper.trace'))
    assert_equal before, File.binread(@current)
    assert_empty Dir.glob(File.join(@root, 'sourcetree-actions.*'))
  end

  def test_sync_failure_after_pause_reopens_without_overwriting
    before = File.binread(@current)
    path = action_path(@deployed, File.basename(@items.first.fetch('target')))
    pause_body = "SOURCETREE_NEEDS_REOPEN=1\n/bin/rm -- #{path.shellescape}"
    out, err, result, = run_fixture(wrapper_stubs(pause_body))
    refute result.success?, out + err
    assert_includes out + err, '退出后菜单合并失败'
    assert_equal ['pause', 'reopen:1'], File.readlines(File.join(@root, 'wrapper.trace'), chomp: true)
    assert_equal before, File.binread(@current)
    assert_empty Dir.glob(File.join(@root, 'sourcetree-actions.*'))
  end
end
