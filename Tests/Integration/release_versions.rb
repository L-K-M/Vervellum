# Exercise the tagged workflow before pushing a real tag. In a job container
# Actions defaults to sh (dash on Ubuntu), unlike the macOS runner's Bash.
require 'tempfile'
require 'yaml'

jobs = YAML.safe_load(File.read('.github/workflows/release.yml')).fetch('jobs')
%w[linux release].each do |name|
  job = jobs.fetch(name)
  step = job.fetch('steps').find { |s| s['name'] == 'Version from tag' }
  shell = step.fetch('shell', job.key?('container') ? 'dash' : 'bash')
  { 'v0.3.1' => '0.3.1', 'v1.2.0-beta.1' => '1.2.0~beta.1' }.each do |tag, deb|
    Tempfile.create('versions') do |out|
      env = { 'GITHUB_ENV' => out.path, 'GITHUB_REF_NAME' => tag }
      abort "#{name} failed for #{tag} in #{shell}" unless system(env, shell, '-ec', step.fetch('run'))
      expected = "VERSION=#{tag.delete_prefix('v')}\nDEB_VERSION=#{deb}\n"
      actual = File.read(out.path)
      abort "#{name} returned #{actual.inspect} for #{tag}" unless actual == expected
    end
  end
end
