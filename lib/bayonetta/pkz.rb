module Bayonetta

  class PKZFile < LibBin::Structure

    class FileDescriptor < LibBin::Structure
      uint32 :offset_name
      uint32 :offset_compression
      uint64 :size
      uint64 :offset
      uint64 :compressed_size
      string :name, offset: 'offset_name + ..\header.offset_file_descriptors + ..\header.num_files * 0x20'
      string :compression, offset: 'offset_compression + ..\header.offset_file_descriptors + ..\header.num_files * 0x20'
    end

    class Header < LibBin::Structure
      uint32 :id
      int32  :unknown
      uint64 :size
      uint32 :num_files
      uint32 :offset_file_descriptors
      uint32 :length_file_name_table
      uint32 :unknown
    end

    register_field :header, Header
    register_field :file_descriptors, FileDescriptor, count: 'header.num_files',
                   offset: 'header.offset_file_descriptors + __iterator * 0x20', sequence: true

    def self.is_big?(f)
      id = LibBin::UInt8.load(f, offset: 0, length: 4).pack("C4")
      raise "Invalid id #{id.inspect}!" if id != "pkzl".b
      f_size = f.is_a?(String) ? f.bytesize : f.size
      block = lambda { |endian|
        size = LibBin::Int64.load(f, endian: endian, offset: 8)
        size == f_size
      }
      big = block.call(:big)
      small = block.call(:little)
      f.rewind if f.respond_to?(:rewind)
      raise "Invalid data!" unless big ^ small
      return big
    end

    def self.load(input_name)
      input = (input_name.respond_to?(:read) && input_name.respond_to?(:seek)) ? input_name : File.binread(input_name)
      input_big = is_big?(input)
      pkz = self::new
      pkz.instance_variable_set(:@__was_big, input_big)
      pkz.__load(input, endian: input_big ? :big : :little)

      pkz
    end

  end

end
