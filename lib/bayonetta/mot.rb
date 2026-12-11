module Bayonetta

  module MOTRemaper

    def remap_bones(map)
      @records.each { |r|
        if map[r.bone_index]
          r.bone_index = map[r.bone_index]
        end
      }
    end

  end

  module MOTDecoder

    def decode_frame(frame_index)
      raise "Invalid frame number #{frame_index} (#{0} - #{@header.frame_count}!" if frame_index < 0 || frame_index >= @header.frame_count
      tracks = Hash::new { |h,k| h[k] = {} }
      @records.each_with_index { |r, i|
        if r.interpolation_type != -1
          if r.interpolation_type == 0
            tracks[r.bone_index][r.animation_track] = r.value
          else
            tracks[r.bone_index][r.animation_track] = @interpolations[i].value(frame_index)
          end
        end
      }
      tracks
    end

    def decode
      tracks = Hash::new { |h,k| h[k] = {} }
      motion = {}
      motion[:flag] = @header.flag
      motion[:frame_count] = frame_count = @header.frame_count
      motion[:tracks] = tracks
      @records.each_with_index { |r, i|
        if r.interpolation_type != -1
          if r.interpolation_type == 0
            tracks[r.bone_index][r.animation_track] = [r.value] * frame_count
          else
            tracks[r.bone_index][r.animation_track] = @interpolations[i].values(frame_count)
          end
        end
      }
      motion
    end

  end

  module QuantizedValues
    def get_p(i)
      @p + @keys[i].cp * @dp
    end

    def get_m1(i)
      @m1 + @keys[i].cm1 * @dm1
    end

    def get_m0(i)
      @m0 + @keys[i].cm0 * @dm0
    end
  end

  module DirectValues
    def get_p(i)
      @keys[i].p
    end

    def get_m1(i)
      @keys[i].m1
    end

    def get_m0(i)
      @keys[i].m0
    end
  end

  module AbsoluteIndexes
    def key_frame_indexes
      @keys.collect { |k| k.index }
    end
  end

  module RelativeIndexes
    def key_frame_indexes
      index = 0
      @keys.collect { |k| index += k.index }
    end
  end

  module KeyFrameInterpolate
    def interpol(frame, start_index, stop_index, i)
      p_0 = get_p(i)
      p_1 = get_p(i+1)
      m_0 = get_m1(i)
      m_1 = get_m0(i+1)
      t = (frame - start_index).to_f / (stop_index - start_index)
      (2 * t*t*t - 3 * t*t + 1)*p_0 + (t*t*t - 2 * t*t + t)*m_0 + (-2 * t*t*t + 3 * t*t)*p_1 + (t*t*t - t * t)*m_1
    end

    def values(frame_count)
      vs = [0.0]*frame_count
      kfis = key_frame_indexes
      kfis.each_cons(2).each_with_index { |(start_index, stop_index), i|
        (start_index..stop_index).each { |frame|
          vs[frame] = interpol(frame, start_index, stop_index, i)
        }
      }
      (0...kfis.first).each { |i|
        vs[i] = vs[kfis.first]
      }
      ((kfis.last+1)...frame_count).each { |i|
        vs[i] = vs[kfis.last]
      }
      vs
    end

    def value(frame_index)
      kfis = key_frame_indexes
      if frame_index <= kfis.first
        return get_p(0)
      elsif frame_index >= kfis.last
        return get_p(kfis.length - 1)
      else
        kfis.each_cons(2).each_with_index { |(start_index, stop_index), i|
          if frame_index <= stop_index && frame_index >= start_index
            return interpol(frame_index, start_index, stop_index, i)
          end
        }
      end
    end

  end

  class MOT2File < LibBin::Structure
    include Alignment
    include MOTDecoder
    include MOTRemaper

    class Interpolation1 < LibBin::Structure
      float :keys, count: '..\records[__index]\num_keys'

      def values(frame_count)
        count = frame_count
        @keys + [@keys.last] * (count - keys.length)
      end

      def value(frame_index)
        v = @keys[frame_index]
        v = @keys.last unless v
        v
      end

    end

    class Interpolation2 < LibBin::Structure
      float :p
      float :dp
      uint16 :keys, count: '..\records[__index]\num_keys'

      def values(frame_count)
        count = frame_count
        res = @keys.collect { |k| @p + k*@dp }
        res + [res.last] * (frame_count - keys.length)
      end

      def value(frame_index)
        cp = @keys[frame_index]
        cp = @keys.last unless cp
        @p + cp*@dp
      end

    end

    class Interpolation3 < LibBin::Structure
      pghalf :p
      pghalf :dp
      uint8 :keys, count: '..\records[__index]\num_keys'

      def values(frame_count)
        count = frame_count
        res = @keys.collect { |k| @p + k*@dp }
        res + [res.last] * (frame_count - keys.length)
      end

      def value(frame_index)
        cp = @keys[frame_index]
        cp = @keys.last unless cp
        @p + cp*@dp
      end

    end

    class Key4 < LibBin::Structure
      uint16 :index
      skip 2
      float :p
      float :m0
      float :m1
    end

    class Interpolation4 < LibBin::Structure
      include DirectValues
      include AbsoluteIndexes
      include KeyFrameInterpolate
      register_field :keys, Key4, count: '..\records[__index]\num_keys'

      def __size(previous_offset: 0, parent: nil, index: nil)
        @keys.length * 16
      end

    end

    class Key5 < LibBin::Structure
      uint16 :index
      uint16 :cp
      uint16 :cm0
      uint16 :cm1
    end

    class Interpolation5 < LibBin::Structure
      include QuantizedValues
      include AbsoluteIndexes
      include KeyFrameInterpolate
      float :p
      float :dp
      float :m0
      float :dm0
      float :m1
      float :dm1
      register_field :keys, Key5, count: '..\records[__index]\num_keys'

      def __size(previous_offset: 0, parent: nil, index: nil)
        24 + @keys.length * 8
      end

    end

    class Key6 < LibBin::Structure
      uint8 :index
      uint8 :cp
      uint8 :cm0
      uint8 :cm1
    end

    class Interpolation6 < LibBin::Structure
      include QuantizedValues
      include AbsoluteIndexes
      include KeyFrameInterpolate
      pghalf :p
      pghalf :dp
      pghalf :m0
      pghalf :dm0
      pghalf :m1
      pghalf :dm1
      register_field :keys, Key6, count: '..\records[__index]\num_keys'

      def __size(previous_offset: 0, parent: nil, index: nil)
        12 + @keys.length * 4
      end

    end

    class Key7 < LibBin::Structure
      uint8 :index
      uint8 :cp
      uint8 :cm0
      uint8 :cm1
    end

    class Interpolation7 < LibBin::Structure
      include QuantizedValues
      include RelativeIndexes
      include KeyFrameInterpolate
      pghalf :p
      pghalf :dp
      pghalf :m0
      pghalf :dm0
      pghalf :m1
      pghalf :dm1
      register_field :keys, Key7, count: '..\records[__index]\num_keys'

      def __size(previous_offset: 0, parent: nil, index: nil)
        12 + @keys.length * 4
      end

    end

    class Key8 < LibBin::Structure
      uint16_be :index
      uint8 :cp
      uint8 :cm0
      uint8 :cm1
    end

    class Interpolation8 < LibBin::Structure
      include QuantizedValues
      include AbsoluteIndexes
      include KeyFrameInterpolate
      pghalf :p
      pghalf :dp
      pghalf :m0
      pghalf :dm0
      pghalf :m1
      pghalf :dm1
      register_field :keys, Key8, count: '..\records[__index]\num_keys'

      def __size(previous_offset: 0, parent: nil, index: nil)
        12 + @keys.length * 5
      end

    end

    class Record < LibBin::Structure
      int16 :bone_index
      int8 :animation_track
      int8 :interpolation_type
      int16 :num_keys
      int16 :u_a
      uint32 :offset

      def value
        raise "Only animation track 1 have a value" unless @interpolation_type == 0 
        [@offset].pack("L").unpack("F").first
      end
    end

    class Header < LibBin::Structure
      string :id, 4
      uint32 :version
      uint16 :flag
      uint16 :frame_count
      uint32 :offset_records
      uint32 :num_records
      int8 :u_a, count: 4
      string :name, 16
    end

    register_field :header, Header
    register_field :records, Record, count: 'header\num_records', offset: 'header\offset_records'
    register_field :terminator, Record, offset: 'header\offset_records + 12*header\num_records'
    choice :interpolations, 'records[__iterator]\interpolation_type',
      { -1 => nil, 0 => nil,
        1 => Interpolation1, 2 => Interpolation2, 3 => Interpolation3,
        4 => Interpolation4, 5 => Interpolation5, 6 => Interpolation6,
        7 => Interpolation7, 8 => Interpolation8 },
      count: 'header\num_records', sequence: true,
      offset: 'records[__iterator]\offset + header\offset_records + 12*__iterator'

    def self.is_bayo2?(f)
      id = LibBin::UInt8.load(f, offset: 0, length: 4).pack("C4")
      raise "Invalid id #{id.inspect}!" if id != "mot\0".b
      version = LibBin::UInt32.load(f, endian: :little, offset: 4)
      f.rewind if f.respond_to?(:rewind)
      version == 0x20120405 || version == 0x05041220
    end

    def self.is_big?(f)
      id = LibBin::UInt8.load(f, offset: 0, length: 4).pack("C4")
      raise "Invalid id #{id.inspect}!" if id != "mot\0".b
      block = lambda { |endian|
        LibBin::Int32.load(f, endian: endian, offset: 4) == 0x20120405
      }
      big = block.call(:big)
      small = block.call(:little)
      f.rewind if f.respond_to?(:rewind)
      raise "Invalid data!" unless big ^ small
      return big
    end

    def self.convert(input_name, output_name, input_big = true, output_big = false)
      input = File.open(input_name, "rb")
      id = input.read(4).unpack("a4").first
      raise "Invalid file type #{id}!" unless id == "mot\0".b
      output = File.open(output_name, "wb")
      output.write("\x00"*input.size)
      input.seek(0);
      output.seek(0);

      unless is_bayo2?(input)
        mot = MOTFile::new
      else
        mot = self::new
      end
      mot.__convert(input, output, input_endian: input_big ? :big : :little, output_endian: output_big ? :big : :little)

      input.close
      output.close
    end

    def self.load_input(input)
      input_big = is_big?(input)
      mot = self::new
      mot.instance_variable_set(:@__was_big, input_big)
      mot.__load(input, endian: input_big ? :big : :little)
      mot
    end

    def self.load(input_name)
      input = (input_name.respond_to?(:read) && input_name.respond_to?(:seek)) ? input_name : File.binread(input_name)
      return MOTFile::load_input(input) unless is_bayo2?(input)
      load_input(input)
    end

    def dump(output_name, output_big = false)
      if output_name.respond_to?(:write) && output_name.respond_to?(:seek)
        output = output_name
      else
        output = File.open(output_name, "wb")
      end
      output.rewind

      __dump(output, endian: output_big ? :big : :little)
      sz = output.size
      sz = align(sz, 0x4)
      if sz > output.size
        output.seek(sz-1)
        output.write("\x00")
      end

      output.close unless output_name.respond_to?(:write) && output_name.respond_to?(:seek)
      self
    end

    def was_big?
      @__was_big
    end

  end

  class MOTFile < LibBin::Structure
    include MOTDecoder
    include MOTRemaper

    class Interpolation1 < LibBin::Structure
      float :keys, count: '..\records[__index]\num_keys'

      def values(frame_count)
        count = frame_count
        @keys + [@keys.last] * (count - keys.length)
      end

      def value(frame_index)
        v = @keys[frame_index]
        v = @keys.last unless v
        v
      end

    end

    class Key4 < LibBin::Structure
      uint16 :index
      uint16 :cp
      uint16 :cm0
      uint16 :cm1

      def initialize
        @index = 0
        @cp = 0
        @cm0 = 0
        @cm1 = 0
      end

    end

    class Interpolation4 < LibBin::Structure
      include QuantizedValues
      include AbsoluteIndexes
      include KeyFrameInterpolate
      float :p
      float :dp
      float :m0
      float :dm0
      float :m1
      float :dm1
      register_field :keys, Key4, count: '..\records[__index]\num_keys'

      def __size(previous_offset: 0, parent: nil, index: nil)
        24 + @keys.length*8
      end

    end

    class Key6 < LibBin::Structure
      uint8 :index
      uint8 :cp
      uint8 :cm0
      uint8 :cm1

      def initialize
        @index = 0
        @cp = 0
        @cm0 = 0
        @cm1 = 0
      end
    end

    class Interpolation6 < LibBin::Structure
      include QuantizedValues
      include RelativeIndexes
      include KeyFrameInterpolate
      pghalf :p
      pghalf :dp
      pghalf :m0
      pghalf :dm0
      pghalf :m1
      pghalf :dm1
      register_field :keys, Key6, count: '..\records[__index]\num_keys'

      def __size(previous_offset: 0, parent: nil, index: nil)
        12 + @keys.length*4
      end

    end

    class Key7 < LibBin::Structure
      uint16 :index
      skip 1
      uint8 :cp
      uint8 :cm0
      uint8 :cm1

      def initialize
        @index = 0
        @cp = 0
        @cm0 = 0
        @cm1 = 0
      end
    end

    class Interpolation7 < LibBin::Structure
      include QuantizedValues
      include AbsoluteIndexes
      include KeyFrameInterpolate
      pghalf :p
      pghalf :dp
      pghalf :m0
      pghalf :dm0
      pghalf :m1
      pghalf :dm1
      register_field :keys, Key7, count: '..\records[__index]\num_keys'

      def __size(previous_offset: 0, parent: nil, index: nil)
        12 + @keys.length * 6
      end

    end

    class Record < LibBin::Structure
      int16 :bone_index
      int8 :animation_track
      int8 :interpolation_type
      int16 :num_keys
      int16 :u_a
      uint32 :offset

      def value
        raise "Only animation track 1 have a value" unless @interpolation_type == 0 
        [@offset].pack("L").unpack("F").first
      end
    end

    class Header < LibBin::Structure
      string :id, 4
      uint16 :flag
      uint16 :frame_count
      uint32 :offset_records
      uint32 :num_records
    end

    register_field :header, Header
    register_field :records, Record, count: 'header\num_records', offset: 'header\offset_records'
    choice :interpolations, 'records[__iterator]\interpolation_type',
      { -1 => nil, 0 => nil,
        1 => Interpolation1, 4 => Interpolation4, 6 => Interpolation6, 7 => Interpolation7 },
      count: 'header\num_records',
      sequence: true,
      offset: 'records[__iterator]\offset'

    def self.is_bayo2?(f)
      MOT2File.is_bayo2?(f)
    end

    def self.is_big?(f)
      id = LibBin::UInt8.load(f, offset: 0, length: 4).pack("C4")
      raise "Invalid id #{id.inspect}!" if id != "mot\0".b
      f_size = f.is_a?(String) ? f.bytesize : f.size
      block = lambda { |endian|
        offset_records = LibBin::Int32.load(f, endian: endian, offset: 8)
        num_records = LibBin::Int32.load(f, endian: endian, offset: 12)
        num_records >= 0 && num_records*12 < f_size && offset_records > 0 && offset_records < f_size
      }
      big = block.call(:big)
      small = block.call(:little)
      f.rewind if f.respond_to?(:rewind)
      raise "Invalid data!" unless big ^ small
      return big
    end

    def self.convert(input_name, output_name, input_big = true, output_big = false)
      input = File.open(input_name, "rb")
      id = input.read(4).unpack("a4").first
      raise "Invalid file type #{id}!" unless id == "mot\0".b
      output = File.open(output_name, "wb")
      output.write("\x00"*input.size)
      input.seek(0);
      output.seek(0);

      if is_bayo2?(input)
        mot = MOT2File::new
      else
        mot = self::new
      end
      mot.__convert(input, output, input_endian: input_big ? :big : :little, output_endian: output_big ? :big : :little)

      input.close
      output.close
    end

    def self.load_input(input)
      input_big = is_big?(input)
      mot = self::new
      mot.instance_variable_set(:@__was_big, input_big)
      mot.__load(input, endian: input_big ? :big : :little)
      mot
    end

    def self.load(input_name)
      input = (input_name.respond_to?(:read) && input_name.respond_to?(:seek)) ? input_name : File.binread(input_name)
      return MOT2File::load_input(input) if is_bayo2?(input)
      load_input(input)
    end

    def was_big?
      @__was_big
    end

    def dump(output_name, output_big = false)
      if output_name.respond_to?(:write) && output_name.respond_to?(:seek)
        output = output_name
      else
        output = File.open(output_name, "wb")
      end
      output.rewind

      __dump(output, endian: output_big ? :big : :little)
      output.close unless output_name.respond_to?(:write) && output_name.respond_to?(:seek)
      self
    end

  end

end
