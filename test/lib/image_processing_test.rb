require "test_helper"

class ImageProcessingTest < ActiveSupport::TestCase
  test "libvips trabaja con un hilo y sin caché" do
    ActiveStorage::Blob
    assert_equal 1, Vips.concurrency
    assert_equal 0, Vips.cache_max
  end

  test "analizar y sacar variantes comparten un solo turno" do
    [ ActiveStorage::AnalyzeJob, ActiveStorage::TransformJob ].each do |job|
      assert_equal "ActiveStorageImages", job.concurrency_group
      assert_equal 1, job.concurrency_limit
    end
  end
end
