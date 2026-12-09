/**
 * Tencent is pleased to support the open source community by making Tars available.
 *
 * Copyright (C) 2016THL A29 Limited, a Tencent company. All rights reserved.
 *
 * Licensed under the BSD 3-Clause License (the "License"); you may not use this file except 
 * in compliance with the License. You may obtain a copy of the License at
 *
 * https://opensource.org/licenses/BSD-3-Clause
 *
 * Unless required by applicable law or agreed to in writing, software distributed 
 * under the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR 
 * CONDITIONS OF ANY KIND, either express or implied. See the License for the 
 * specific language governing permissions and limitations under the License.
 */

//
//  TarsInputStream.m
//
//  Created by 壬俊 易 on 12-1-13.
//  Copyright (c) 2012年 Tencent. All rights reserved.
//

#import "TarsInputStream.h"
#import "TarsObject.h"

static u32 unpack_8(u8* val8, u8* src)
{
	*val8 =*src;
	return 1;
}

static u32 unpack_16(u16* val16, u8* src)
{
#if __LITTLE_ENDIAN
	*val16 = (((u16)src[1]) << 8) | ((u16)src[0]);
#else	
	*val16 = (((u16)src[0]) << 8) | ((u16)src[1]);
#endif
	return 2;
}

static u32 unpack_32(u32* val32, u8* src)
{
#if __LITTLE_ENDIAN
	*val32 = (((unsigned long)src[3]) << 24) | 
    (((unsigned long)src[2]) << 16) |
    (((unsigned long)src[1]) << 8) |
    ((unsigned long)src[0]);
#else
	*val32 = (((unsigned long)src[0]) << 24) |
    (((unsigned long)src[1]) << 16) |
    (((unsigned long)src[2]) << 8) |
    ((unsigned long)src[3]);
#endif
	return 4;
}

static u32 unpack_64(u64* val64, u8* src)
{
#if __LITTLE_ENDIAN
    *val64 = (((unsigned long long)src[7]) << 56) |
    (((unsigned long long)src[6]) << 48) |
    (((unsigned long long)src[5]) << 40) |
    (((unsigned long long)src[4]) << 32) |
    (((unsigned long long)src[3]) << 24) |
    (((unsigned long long)src[2]) << 16) |
    (((unsigned long long)src[1]) << 8) |
    ((unsigned long long)src[0]);
#else
    *val64 = (((unsigned long long)src[0]) << 56) |
    (((unsigned long long)src[1]) << 48) |
    (((unsigned long long)src[2]) << 40) |
    (((unsigned long long)src[3]) << 32) |
    (((unsigned long long)src[4]) << 24) |
    (((unsigned long long)src[5]) << 16) |
    (((unsigned long long)src[6]) << 8) |
    ((unsigned long long)src[7]);
#endif
	return 8;
}

static u32 unpack_n(u8* val, u32 size, u8* src)
{
	register u32 i;
	for (i = 0; i < size; ++i)
	{
		*val++ =*src++;
	}
	return size;
}

#define TARS_MAX_NESTING_DEPTH  (64)

@interface TarsInputStream ()
{
    int _nestingDepth;
}

@property (nonatomic, retain) NSData *dataHolders;

@end

@implementation TarsInputStream

@synthesize headType = _headType;
@synthesize headTag = _headTag;

#pragma mark - Bounds checking

- (long long)remainingLength
{
    if (_cursor < 0 || _cursor > _streamSize)
        return -1;
    return (long long)_streamSize - (long long)_cursor;
}

- (void)ensureAvailable:(long long)length
{
    ASSERT_TRHOW_WS_EXCEPTION(_streamBuffer != NULL || _streamSize == 0);
    ASSERT_TRHOW_WS_EXCEPTION(length >= 0);
    long long remaining = [self remainingLength];
    ASSERT_TRHOW_WS_EXCEPTION(remaining >= 0 && length <= remaining);
}

- (void)advance:(long long)length
{
    [self ensureAvailable:length];
    _cursor = (int)((long long)_cursor + length);
}

- (void)readHeadChecked
{
    ASSERT_TRHOW_WS_EXCEPTION([self readHead]);
}

#pragma mark -

+ (TarsInputStream *)streamWithData:(NSData *)data
{
    if (data == nil)
        return nil;
    ASSERT_TRHOW_WS_EXCEPTION([data length] <= (NSUInteger)INT_MAX);
	TarsInputStream * stream = [[TarsInputStream alloc] init];
    stream.dataHolders = data;
	stream.streamBuffer = (unsigned char *)[data bytes];
	stream.streamSize = (int)[data length];
	return stream;
}

- (id)init
{
	if (self = [super init])
	{
		_headType = TARS_TYPE_UNUSED;
		_headTag = 0;
	}
	return self;
}

- (NSData *)data
{
    return [NSData dataWithBytes:_streamBuffer length:_streamSize];
}

// 读到流末尾或头部不完整时返回 NO，并把 headType/headTag 置为无效值，
// 避免调用方沿用上一次的旧值继续解析导致越界访问。
- (BOOL)peakHead
{
	if (_streamBuffer == NULL || _cursor < 0 || _cursor >= _streamSize)
	{
		_headType = TARS_TYPE_UNUSED;
		_headTag = -1;
		return NO;
	}
	int type = (int)(_streamBuffer[_cursor] & 0x0F);
	int tag = (int)(_streamBuffer[_cursor] >> 4);
	if (tag >= 15)
	{
		if ((long long)_cursor + 1 >= (long long)_streamSize)
		{
			_headType = TARS_TYPE_UNUSED;
			_headTag = -1;
			return NO;
		}
		tag = (int)(_streamBuffer[_cursor + 1]);
	}
	_headType = type;
	_headTag = tag;
	return YES;
}

- (BOOL)readHead
{
	if (![self peakHead])
		return NO;
	_cursor += (_streamBuffer[_cursor] >> 4) >= 15 ? 2 : 1;
	return YES;
}

- (char)readInt1
{
	[self ensureAvailable:1];
	u8 val;
	_cursor += unpack_8( &val, &_streamBuffer[_cursor] );
	return (char)val;
}

- (short)readInt2
{
	[self ensureAvailable:2];
	u16 val;
	_cursor += unpack_16( &val, &_streamBuffer[_cursor] );
	return (short)val;
}

- (int)readInt4
{
	[self ensureAvailable:4];
	u32 val;
	_cursor += unpack_32( &val, &_streamBuffer[_cursor] );
	return (int)val;
}

- (long long)readInt8
{
	[self ensureAvailable:8];
	u64 val;
	_cursor += unpack_64(&val, &_streamBuffer[_cursor]);
	return (long long)val;
}

- (long long)readInt:(int)tag
{
	[self readHeadChecked];
    ASSERT_TRHOW_WS_EXCEPTION(_headTag == tag);
    switch (_headType) {
        case TARS_TYPE_ZERO:
            return 0;
        case TARS_TYPE_INT1:
            return [self readInt1];
        case TARS_TYPE_INT2:
            return [self readInt2];
        case TARS_TYPE_INT4:
            return [self readInt4];
        case TARS_TYPE_INT8:
            return [self readInt8];
        default:
            ASSERT_TRHOW_WS_EXCEPTION(0);
            break;
    }
}

- (float)readFloat:(int)tag
{
    [self readHeadChecked];
    ASSERT_TRHOW_WS_EXCEPTION(_headTag == tag);
	ASSERT_TRHOW_WS_EXCEPTION(_headType == TARS_TYPE_FLOAT);
    return [self readFloat];
}

- (double)readDouble:(int)tag
{
    [self readHeadChecked];
    ASSERT_TRHOW_WS_EXCEPTION(_headTag == tag);
	ASSERT_TRHOW_WS_EXCEPTION(_headType == TARS_TYPE_DOUBLE);
    return [self readDouble];
}

- (float)readFloat
{
    [self ensureAvailable:4];
    float val;
	_cursor += unpack_32((u32 *)&val, &_streamBuffer[_cursor]);
	return val;
}

- (double)readDouble
{
    [self ensureAvailable:8];
    double val;
	_cursor += unpack_64((u64 *)&val, &_streamBuffer[_cursor]);
	return val;
}

- (unsigned char *)readBytes:(unsigned int)length
{
    [self ensureAvailable:(long long)length];
    unsigned char *bytes = (unsigned char *)malloc(length > 0 ? length : 1);
    ASSERT_TRHOW_WS_EXCEPTION(bytes != NULL);
    if (length > 0)
        memcpy(bytes, &_streamBuffer[_cursor], length);
    _cursor += length;
    return bytes;
}

- (void)skip:(unsigned int)lenght
{
    long long remaining = [self remainingLength];
    if (remaining < 0)
        return;
    _cursor = (long long)lenght >= remaining ? _streamSize : (int)((long long)_cursor + lenght);
}

- (NSData *)readDataWithSize:(int)size
{
    ASSERT_TRHOW_WS_EXCEPTION(size >= 0);
    unsigned char *bytes = [self readBytes:(unsigned int)size];
    return [NSData dataWithBytesNoCopy:bytes length:(NSUInteger)size];
}

- (NSNumber *)readNumber:(int)tag required:(BOOL)required
{
    [self peakHead];
    if (_headTag != tag) 
    {
        ASSERT_TRHOW_WS_EXCEPTION(required == NO);
        return nil;
    }
    else
    {
        [self readHeadChecked];
        switch (_headType) 
        {
            case TARS_TYPE_ZERO:
                return @((char)0);
            case TARS_TYPE_INT1:
                return @((char)[self readInt1]);
            case TARS_TYPE_INT2:
                return @((short)[self readInt2]);
            case TARS_TYPE_INT4:
                return @([self readInt4]);
            case TARS_TYPE_INT8:
                return @([self readInt8]);
            case TARS_TYPE_FLOAT:
                return @([self readFloat]);
            case TARS_TYPE_DOUBLE:
                return @([self readDouble]);
            default:
                ASSERT_TRHOW_WS_EXCEPTION(0);
                break;
        }
    }
}

- (NSString *)readString:(int)tag required:(BOOL)required
{
    [self peakHead];
    if (_headTag != tag) 
    {
        ASSERT_TRHOW_WS_EXCEPTION(required == NO);
        return nil;
    }
    else
    {
        [self readHeadChecked];
        long long length = 0;
        if (_headType == TARS_TYPE_STRING1) 
        {
            length = (u8)[self readInt1];
        }
        else if (_headType == TARS_TYPE_STRING4) 
        {
            length = (u32)[self readInt4];
        }
        else 
        {
            ASSERT_TRHOW_WS_EXCEPTION(0);
        }
        [self ensureAvailable:length];
        NSString * str = [[NSString alloc] initWithBytes:&_streamBuffer[_cursor] 
                                                  length:(NSUInteger)length 
                                                encoding:NSUTF8StringEncoding];
        _cursor += (int)length;
        return str ?: @"";
    }
}

- (NSData *)readData:(int)tag required:(BOOL)required
{
    [self peakHead];
    if (_headTag != tag) 
    {
        ASSERT_TRHOW_WS_EXCEPTION(required == NO);
        return nil;
    }
    else
    {
        [self readHeadChecked];
        ASSERT_TRHOW_WS_EXCEPTION(_headType == TARS_TYPE_SIMPLE_LIST);
        [self readHeadChecked];
        ASSERT_TRHOW_WS_EXCEPTION(_headType == TARS_TYPE_INT1 && _headTag == 0);
        long long size = [self readInt:0];
        [self ensureAvailable:size];
        void *data = (void *)&_streamBuffer[_cursor];
        _cursor += (int)size;
        return [NSMutableData dataWithBytes:data length:(NSUInteger)size];
    }
}

- (void)skipToStructEnd
{
    for (int level = 1; level >= 1; )
    {
        [self readHeadChecked];
        switch (_headType) 
        {
            case TARS_TYPE_INT1:
                [self advance:1];
                break;
            case TARS_TYPE_INT2:
                [self advance:2];
                break;
            case TARS_TYPE_INT4:
            case TARS_TYPE_FLOAT:
                [self advance:4];
                break;
            case TARS_TYPE_INT8:
            case TARS_TYPE_DOUBLE:
                [self advance:8];
                break;
            case TARS_TYPE_STRING1:
                [self advance:(u8)[self readInt1]];
                break;
            case TARS_TYPE_STRING4:
                [self advance:(u32)[self readInt4]];
                break;
            case TARS_TYPE_MAP:
            case TARS_TYPE_LIST:
            {
                long long count = [self readInt:0];
                ASSERT_TRHOW_WS_EXCEPTION(count >= 0 && count <= [self remainingLength]);
                break;
            }
            case TARS_TYPE_STRUCT_S:
                level++;
                ASSERT_TRHOW_WS_EXCEPTION(level <= TARS_MAX_NESTING_DEPTH);
                break;
            case TARS_TYPE_STRUCT_E:
                level--;
                break;
            case TARS_TYPE_ZERO:
                break;
            case TARS_TYPE_SIMPLE_LIST:
                [self readHeadChecked];
                ASSERT_TRHOW_WS_EXCEPTION(_headType == TARS_TYPE_INT1 && _headTag == 0);
                [self advance:[self readInt:0]];
                break;
            default:
                ASSERT_TRHOW_WS_EXCEPTION(0);
                break;
        }
    }
    ASSERT_TRHOW_WS_EXCEPTION(_headType == TARS_TYPE_STRUCT_E);
}

- (id)readObject:(int)tag required:(BOOL)required description:(Class)theClass
{
    [self peakHead];
    if (_headTag != tag) 
    {
        ASSERT_TRHOW_WS_EXCEPTION(required == NO);
        return nil;
    }
    else
    {
        [self readHeadChecked];
        ASSERT_TRHOW_WS_EXCEPTION(_headType == TARS_TYPE_STRUCT_S);
        id obj = [[theClass alloc] init];
        [self peakHead];
        if (_headTag == 0 && _headType == TARS_TYPE_STRUCT_E) {
            [self readHeadChecked];
            return obj;
        }
        
        ASSERT_TRHOW_WS_EXCEPTION([obj respondsToSelector:@selector(__unpack:)]);
        ASSERT_TRHOW_WS_EXCEPTION(_nestingDepth < TARS_MAX_NESTING_DEPTH);
        _nestingDepth++;
        @try {
            [obj __unpack:self];
            [self skipToStructEnd];
        }
        @finally {
            _nestingDepth--;
        }
        return obj;
    }
}

- (NSArray *)readArray:(int)tag required:(BOOL)required description:(id)description
{
    [self peakHead];
    if (_headTag != tag) {
        ASSERT_TRHOW_WS_EXCEPTION(required == NO);
        return nil;
    }
    else {
        [self readHeadChecked];
        ASSERT_TRHOW_WS_EXCEPTION(_headType == TARS_TYPE_LIST);
        long long count = [self readInt:0];
        // 每个元素至少占 1 字节（头部），数量不可能超过剩余字节数
        ASSERT_TRHOW_WS_EXCEPTION(count >= 0 && count <= [self remainingLength]);
        NSMutableArray *array = [NSMutableArray arrayWithCapacity:(NSUInteger)count];
        for (; count > 0; count--) {
            id item = [self readAnything:0 required:YES description:description];
            ASSERT_TRHOW_WS_EXCEPTION(item != nil);
            [array addObject:item];
        }
        return array;
    }
}

- (NSDictionary *)readDictionary:(int)tag required:(BOOL)required description:(TarsPair *)description
{
    [self peakHead];
    if (_headTag != tag) 
    {
        ASSERT_TRHOW_WS_EXCEPTION(required == NO);
        return nil;
    }
    else
    {
        [self readHeadChecked];
        ASSERT_TRHOW_WS_EXCEPTION(_headType == TARS_TYPE_MAP);
        long long count = [self readInt:0];
        // 每个键值对至少占 2 字节（key/value 各一个头部）
        ASSERT_TRHOW_WS_EXCEPTION(count >= 0 && count * 2 <= [self remainingLength]);
        NSMutableDictionary *dictionary = [NSMutableDictionary dictionaryWithCapacity:(NSUInteger)count];
        for (; count > 0; count--) 
        {
            id key = [self readAnything:0 required:YES description:description.key];
            id obj = [self readAnything:1 required:YES description:description.value];
            ASSERT_TRHOW_WS_EXCEPTION(key != nil && obj != nil);
            dictionary[key] = obj;
        };
        return dictionary;
    }
}

- (id)readAnything:(int)tag required:(BOOL)required description:(id)description
{
    if ([description isKindOfClass:[TarsPair class]]) 
    {
        TarsPair *pair = (TarsPair *)description;
        if (pair.key == nil) 
        {
            return [self readArray:tag required:required description:pair.value];
        }
        else
        {
            return [self readDictionary:tag required:required description:pair];
        }
    }
    else
    {
        if ([description isSubclassOfClass:[NSNumber class]]) 
        {
            return [self readNumber:tag required:required];
        }
        else if ([description isSubclassOfClass:[NSString class]]) 
        {
            return [self readString:tag required:required];
        }
        else if ([description isSubclassOfClass:[TarsObject class]]) 
        {
            return [self readObject:tag required:required description:description];
        }
        else if ([description isSubclassOfClass:[NSData class]]) 
        {
            return [self readData:tag required:required];
        }
        else
        {
            ASSERT_TRHOW_WS_EXCEPTION(0);
        }
    }
}

@end
